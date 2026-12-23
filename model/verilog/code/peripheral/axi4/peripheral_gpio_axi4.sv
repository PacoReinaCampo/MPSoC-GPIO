// Register-mapped GPIO reference model for AXI4.
// The pad input is sampled in the bus clock domain.
// State updates on rising aclk edges with asynchronous active-low reset on aresetn.
module peripheral_gpio_axi4 #(
  // Configure the register window and interface.
  parameter int          GPIO_WIDTH = 32,
  parameter int          ID_WIDTH   = 4,
  parameter logic [31:0] BASE_ADDR  = 32'h00000000
) (
  // AXI4 clock, reset and bus signals.
  input logic aclk,
  input logic aresetn,

  // Level interrupt from enabled trigger status bits.
  output logic irq_o,

  // AXI4 write address channel (AW).
  input  logic [ID_WIDTH - 1:0] awid,
  input  logic [          31:0] awaddr,
  input  logic [           7:0] awlen,
  input  logic [           2:0] awsize,
  input  logic [           1:0] awburst,
  input  logic                  awlock,
  input  logic [           3:0] awcache,
  input  logic [           2:0] awprot,
  input  logic [           3:0] awqos,
  input  logic [           3:0] awregion,
  input  logic                  awvalid,
  output logic                  awready,

  // AXI4 write data channel (W).
  input  logic [31:0] wdata,
  input  logic [ 3:0] wstrb,
  input  logic        wlast,
  input  logic        wvalid,
  output logic        wready,

  // AXI4 write response channel (B).
  output logic [ID_WIDTH - 1:0] bid,
  output logic [           1:0] bresp,
  output logic                  bvalid,
  input  logic                  bready,

  // AXI4 read address channel (AR).
  input  logic [ID_WIDTH - 1:0] arid,
  input  logic [          31:0] araddr,
  input  logic [           7:0] arlen,
  input  logic [           2:0] arsize,
  input  logic [           1:0] arburst,
  input  logic                  arlock,
  input  logic [           3:0] arcache,
  input  logic [           2:0] arprot,
  input  logic [           3:0] arqos,
  input  logic [           3:0] arregion,
  input  logic                  arvalid,
  output logic                  arready,

  // AXI4 read data channel (R).
  output logic [ID_WIDTH - 1:0] rid,
  output logic [          31:0] rdata,
  output logic [           1:0] rresp,
  output logic                  rlast,
  output logic                  rvalid,
  input  logic                  rready,

  // Connect gpio_i to the pad, and use gpio_oe to gate the pad driver.
  input  logic [GPIO_WIDTH-1:0] gpio_i,
  output logic [GPIO_WIDTH-1:0] gpio_o,
  output logic [GPIO_WIDTH-1:0] gpio_oe
);
  // Size of the decoded address window in bytes.
  localparam int WINDOW_SIZE = 36;

  // Byte offsets from BASE_ADDR. Each bit controls the pin with the same index.
  // Bits above GPIO_WIDTH read zero and ignore writes.
  localparam int REG_MODE = 0;  // R/W: 0 push-pull, 1 open-drain.
  localparam int REG_DIRECTION = 4;  // R/W: 0 input, 1 output.
  localparam int REG_OUTPUT = 8;  // R/W: output latch.
  localparam int REG_INPUT = 12;  // R: synchronized pin levels.
  localparam int REG_TR_TYPE = 16;  // R/W: 0 level, 1 edge.
  localparam int REG_TR_LVL0 = 20;  // R/W: low level or falling edge.
  localparam int REG_TR_LVL1 = 24;  // R/W: high level or rising edge.
  localparam int REG_TR_STAT = 28;  // R/W1C: sticky trigger status.
  localparam int REG_IRQ_ENA = 32;  // R/W: interrupt output mask.

  // Status encodings returned by the access task.
  localparam int RESP_OKAY = 0;
  localparam int RESP_SLVERR = 2;
  localparam int RESP_DECERR = 3;

  // Bus protocol encodings.
  localparam int AXI_FIXED = 0;
  localparam int AXI_INCR = 1;
  localparam int AXI_WRAP = 2;

  // Unsigned bus data and byte addresses.
  typedef logic [31:0] word_t;
  // One packed bit per implemented GPIO pin.
  typedef logic [GPIO_WIDTH-1:0] pins_t;

  // State retained across bus cycles.
  typedef struct packed {
    // Per-pin configuration, sample history and latched interrupt events.
    pins_t mode;
    pins_t direction;
    pins_t out_latch;
    pins_t sync_first;
    pins_t sync_level;
    pins_t previous_level;
    pins_t trigger_edge;
    pins_t trigger_low;
    pins_t trigger_high;
    pins_t pending_events;
    pins_t irq_enable;

    // Transaction state for the bus interface.
    // AXI4 write burst address, beat counters, ID, and accumulated response.
    logic signed [31:0] aw_active;
    word_t aw_address;
    logic signed [31:0] aw_count;
    logic signed [31:0] aw_left;
    logic signed [31:0] aw_size;
    logic signed [31:0] aw_burst;
    logic signed [31:0] aw_ident;
    logic signed [31:0] aw_error;
    logic signed [31:0] aw_bad;

    // Buffered AXI4 write-data beat and byte strobes.
    logic signed [31:0] w_pending;
    word_t w_value;
    logic signed [31:0] w_mask;
    logic signed [31:0] w_last;

    // Buffered AXI4 write response.
    logic signed [31:0] b_pending;
    logic signed [31:0] b_ident;
    logic signed [31:0] b_error;

    // AXI4 read burst address, beat counters, and ID.
    logic signed [31:0] ar_active;
    word_t ar_address;
    logic signed [31:0] ar_count;
    logic signed [31:0] ar_left;
    logic signed [31:0] ar_size;
    logic signed [31:0] ar_burst;
    logic signed [31:0] ar_ident;
    logic signed [31:0] ar_bad;

    // Buffered AXI4 read response beat.
    logic signed [31:0] r_pending;
    word_t r_value;
    logic signed [31:0] r_ident;
    logic signed [31:0] r_error;
    logic signed [31:0] r_last;
  } state_t;

  // Read payload and completion status from one register access.
  typedef struct packed {
    // Read data and error code reported to the bus adapter.
    word_t data;
    int err;
  } result_t;

  // Stored state and its combinational successor.
  state_t current_state;
  state_t next_state;

  // Convert an integer to the unsigned bus word representation.
  function automatic word_t word(
    input int n  // Integer value
      );
    return word_t'(n);
  endfunction

  // Shift a bus word left without extending its width.
  function automatic word_t shl(input word_t v,  // Source word
                                input int n  // Shift count in bits
                                  );
    return v << n;
  endfunction

  // Convert the exponent to a power of two for size and mask calculations.
  function automatic int pow2(
    input int n  // Base-two exponent
      );
    return 32'd1 << n;
  endfunction

  // Extract an unsigned bit field from a bus word.
  function automatic int field(input word_t v,  // Source word
                               input int lo,  // Lowest selected bit
                               input int width  // Field width in bits
                                 );
    return int'((v >> lo) & ((32'h1 << width) - 1));
  endfunction

  // Return the selected bit as an integer.
  function automatic int bitval(input int n,  // Integer value
                                input int k  // Bit position
                                  );
    return (n >> k) & 1;
  endfunction

  // Test a bit in the byte enable mask.
  function automatic bit has(input int n,  // Byte enable mask
                             input int k  // Bit position
                               );
    return bitval(n, k) == 1;
  endfunction

  // Expand each enabled lane to eight set bits.
  function automatic word_t byte_mask(
    input int m  // Lane enables
      );
    // Expanded write mask accumulated one byte at a time.
    word_t v;
    v = word(0);
    for (int k = 0; k < 4; k++) begin
      if (has(m, k)) begin
        v = (v | shl(word(255), (8 * k)));
      end
    end
    return v;
  endfunction

  // Intersect the two integer bit masks.
  function automatic int iand(input int a,  // Left operand
                              input int b  // Right operand
                                );
    return a & b;
  endfunction

  // Return zero for unsupported sizes or misaligned transfers.
  function automatic int lanes(input word_t addr,  // Byte address
                               input int size  // Log2 of byte count
                                 );
    // Byte offset and transfer length within the word.
    int lo;
    int n;
    if (((size < 0) || (size > 2))) begin
      return 0;
    end
    lo = field(addr, 0, 2);
    n  = pow2(size);
    if ((iand(lo, (n - 1)) != 0)) begin
      return 0;
    end
    return ((pow2(n) - 1) * pow2(lo));
  endfunction

  // Check lane alignment, burst bounds and the lock restriction.
  function automatic bit burst_ok(input word_t addr,  // Byte address
                                  input int count,  // Number of beats
                                  input int size,  // Log2 of byte count
                                  input int burst,  // Burst mode
                                  input int lock_bit  // Exclusive access indicator
                                    );
    // Bytes per beat and bounds for burst calculations.
    int step;
    int low;
    if (((lanes(addr, size) == 0) || (lock_bit != 0) || (burst > 2))) begin
      return 1'b0;
    end
    step = pow2(size);
    low  = field(addr, 0, 12);
    if ((burst == AXI_FIXED)) begin
      return ((count <= 16) && ((low + step) <= 4096));
    end
    if ((burst == AXI_INCR)) begin
      return ((low + (count * step)) <= 4096);
    end
    return ((count == 2) || (count == 4) || (count == 8) || (count == 16));
  endfunction

  // Calculate the address of the next fixed, incrementing or wrapping beat.
  function automatic word_t burst_next(input word_t addr,  // Byte address
                                       input int count,  // Number of beats
                                       input int size,  // Log2 of byte count
                                       input int burst  // Burst mode
                                         );
    // Bytes per beat and bounds for burst calculations.
    int step;
    int span;
    if (((burst == AXI_FIXED) || (size > 2))) begin
      return addr;
    end
    step = pow2(size);
    span = (count * step);
    if (((burst == AXI_WRAP) && (span > 0))) begin
      if ((iand(field(addr, 0, 12), (span - 1)) == (span - step))) begin
        return (addr - word((span - step)));
      end
    end
    return (addr + word(step));
  endfunction

  // The configuration check prevents address-space wrap in the register window.
  function automatic int decode(
    input word_t addr  // Byte address
      );
    // Unsigned displacement from the start of the window.
    word_t delta;
    delta = addr - BASE_ADDR;
    if (delta >= word(WINDOW_SIZE)) return -1;
    return int'(delta & 32'hFFFFFFFC);
  endfunction

  // Only enabled pending events contribute to the interrupt.
  function automatic bit irq_active(
    input state_t s  // Register snapshot
      );
    return |(s.pending_events & s.irq_enable);
  endfunction

  // Read register state without updating trigger or output bits.
  function automatic word_t peek_reg(input state_t s,  // Register snapshot
                                     input int offset  // Byte offset
                                       );
    case (offset)
      REG_MODE:      return word_t'(s.mode);
      REG_DIRECTION: return word_t'(s.direction);
      REG_OUTPUT:    return word_t'(s.out_latch);
      REG_INPUT:     return word_t'(s.sync_level);
      REG_TR_TYPE:   return word_t'(s.trigger_edge);
      REG_TR_LVL0:   return word_t'(s.trigger_low);
      REG_TR_LVL1:   return word_t'(s.trigger_high);
      REG_TR_STAT:   return word_t'(s.pending_events);
      REG_IRQ_ENA:   return word_t'(s.irq_enable);
      default:       return '0;
    endcase
  endfunction

  // Apply byte enables to register writes. TR_STAT clears only written ones.
  task automatic access_reg(inout state_t s,  // Updated GPIO state
                            input word_t addr,  // Byte address
                            input int wr,  // Write request
                            input word_t data,  // Bus payload
                            input int mask,  // Byte enables
                            output result_t result  // Read data and completion code
                              );
    // Register offset, enabled bits and merged pin data.
    int    offset;
    word_t enabled;
    pins_t value;
    result = '{data: '0, err: RESP_OKAY};
    offset = decode(addr);
    if (offset < 0) begin
      result.err = RESP_DECERR;
      return;
    end
    enabled = byte_mask(mask);
    if (wr == 0) begin
      result.data = peek_reg(s, offset) & enabled;  // Unselected byte lanes return zero.
      return;
    end
    if (mask == 0) return;

    value = pins_t'((peek_reg(s, offset) & ~enabled) | (data & enabled));
    case (offset)
      REG_MODE:      s.mode = value;
      REG_DIRECTION: s.direction = value;
      REG_OUTPUT:    s.out_latch = value;
      REG_TR_TYPE:   s.trigger_edge = value;
      REG_TR_LVL0:   s.trigger_low = value;
      REG_TR_LVL1:   s.trigger_high = value;
      REG_TR_STAT:   s.pending_events = s.pending_events & ~pins_t'(data & enabled);
      REG_IRQ_ENA:   s.irq_enable = value;
      default:       result.err = RESP_SLVERR;
    endcase
  endtask

  // Sample the pad with two register stages. Compare consecutive synchronized
  // values for edges, or test the current synchronized value for level triggers.
  // Latch triggers regardless of IRQ_ENA. A simultaneous trigger wins over a clear.
  task automatic tick_gpio(inout state_t s,  // Next pin and interrupt state
                           input state_t current,  // Registered pin state
                           input pins_t pad  // External input levels
                             );
    // Selected low and high conditions for each pin.
    pins_t low_match;
    pins_t high_match;
    s.sync_first     = pad;
    s.sync_level     = current.sync_first;
    s.previous_level = current.sync_level;
    low_match        = ~current.sync_level & (~current.trigger_edge | current.previous_level);
    high_match       = current.sync_level & (~current.trigger_edge | ~current.previous_level);
    s.pending_events = s.pending_events | (current.trigger_low & low_match) | (current.trigger_high & high_match);
  endtask

  // Return the initial register and protocol state.
  function automatic state_t reset_state();
    return '0;
  endfunction

  // Validate the complete GPIO register window.
  initial begin : p_check_configuration
    a_base_alignment :
    assert (BASE_ADDR[1:0] == 2'b00)
    else $fatal(1, "BASE_ADDR must be word aligned");
    a_window_bounds :
    assert (33'(BASE_ADDR) + 33'(WINDOW_SIZE) <= 33'h100000000)
    else $fatal(1, "GPIO register window exceeds the address space");
    a_id_width :
    assert (ID_WIDTH >= 1 && ID_WIDTH <= 16)
    else $fatal(1, "ID_WIDTH must be between 1 and 16");
  end

  // In open-drain mode, output zero drives low and output one releases the pin.
  // Reset disables every driver, including on the synchronous-reset interface.
  assign gpio_o = (aresetn == 1'b1) ? (current_state.out_latch & ~current_state.mode) : '0;
  assign gpio_oe = (aresetn == 1'b1) ? (current_state.direction & ~(current_state.mode & current_state.out_latch)) : '0;

  // Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  always_comb begin : p_next_logic
    // Working copy of the state and intermediate bus values for this cycle.
    state_t  s;
    result_t res;
    int      expected;
    int      mask;
    int      p_aresetn;
    int      p_irq;
    int      p_awid;
    word_t   p_awaddr;
    int      p_awlen;
    int      p_awsize;
    int      p_awburst;
    int      p_awlock;
    int      p_awcache;
    int      p_awprot;
    int      p_awqos;
    int      p_awregion;
    int      p_awvalid;
    int      p_awready;
    word_t   p_wdata;
    int      p_wstrb;
    int      p_wlast;
    int      p_wvalid;
    int      p_wready;
    int      p_bid;
    int      p_bresp;
    int      p_bvalid;
    int      p_bready;
    int      p_arid;
    word_t   p_araddr;
    int      p_arlen;
    int      p_arsize;
    int      p_arburst;
    int      p_arlock;
    int      p_arcache;
    int      p_arprot;
    int      p_arqos;
    int      p_arregion;
    int      p_arvalid;
    int      p_arready;
    int      p_rid;
    word_t   p_rdata;
    int      p_rresp;
    int      p_rlast;
    int      p_rvalid;
    int      p_rready;

    p_aresetn  = int'(aresetn);
    p_irq      = 0;
    p_awid     = int'(awid);
    p_awaddr   = awaddr;
    p_awlen    = int'(awlen);
    p_awsize   = int'(awsize);
    p_awburst  = int'(awburst);
    p_awlock   = int'(awlock);
    p_awcache  = int'(awcache);
    p_awprot   = int'(awprot);
    p_awqos    = int'(awqos);
    p_awregion = int'(awregion);
    p_awvalid  = int'(awvalid);
    p_awready  = 0;
    p_wdata    = wdata;
    p_wstrb    = int'(wstrb);
    p_wlast    = int'(wlast);
    p_wvalid   = int'(wvalid);
    p_wready   = 0;
    p_bid      = 0;
    p_bresp    = 0;
    p_bvalid   = 0;
    p_bready   = int'(bready);
    p_arid     = int'(arid);
    p_araddr   = araddr;
    p_arlen    = int'(arlen);
    p_arsize   = int'(arsize);
    p_arburst  = int'(arburst);
    p_arlock   = int'(arlock);
    p_arcache  = int'(arcache);
    p_arprot   = int'(arprot);
    p_arqos    = int'(arqos);
    p_arregion = int'(arregion);
    p_arvalid  = int'(arvalid);
    p_arready  = 0;
    p_rid      = 0;
    p_rdata    = word(0);
    p_rresp    = 0;
    p_rlast    = 0;
    p_rvalid   = 0;
    p_rready   = int'(rready);
    s          = current_state;
    res.data   = word(0);
    res.err    = RESP_OKAY;
    if ((p_aresetn == 0)) begin
      s = reset_state();
    end else begin
      p_irq = int'(irq_active(s));

      // Independent address and data buffers feed a register port that gives writes priority.
      // The model accepts cache, protection, QoS, and region attributes as sideband inputs.
      if (((s.aw_active == 0) && (s.b_pending == 0))) begin
        p_awready = 1;
      end
      if (((s.w_pending == 0) && (s.b_pending == 0))) begin
        p_wready = 1;
      end
      if (((s.ar_active == 0) && (s.r_pending == 0))) begin
        p_arready = 1;
      end

      // Hold B and R responses until their respective handshakes.
      p_bvalid = s.b_pending;
      p_bid    = s.b_ident;
      p_bresp  = s.b_error;
      p_rvalid = s.r_pending;
      p_rid    = s.r_ident;
      p_rdata  = s.r_value;
      p_rresp  = s.r_error;
      p_rlast  = s.r_last;
      if (((p_bvalid == 1) && (p_bready == 1))) begin
        s.b_pending = 0;
      end
      if (((p_rvalid == 1) && (p_rready == 1))) begin
        s.r_pending = 0;
      end

      // Capture independent AW, W, and AR handshakes.
      if (((p_awready == 1) && (p_awvalid == 1))) begin
        s.aw_active  = 1;
        s.aw_address = p_awaddr;
        s.aw_count   = (p_awlen + 1);
        s.aw_left    = s.aw_count;
        s.aw_size    = p_awsize;
        s.aw_burst   = p_awburst;
        s.aw_ident   = p_awid;
        s.aw_error   = RESP_OKAY;
        s.aw_bad     = 0;
        if ((!burst_ok(p_awaddr, s.aw_count, p_awsize, p_awburst, p_awlock))) begin
          s.aw_bad   = 1;
          s.aw_error = RESP_SLVERR;
        end
      end
      if (((p_wready == 1) && (p_wvalid == 1))) begin
        s.w_pending = 1;
        s.w_value   = p_wdata;
        s.w_mask    = p_wstrb;
        s.w_last    = p_wlast;
      end
      if (((p_arready == 1) && (p_arvalid == 1))) begin
        s.ar_active  = 1;
        s.ar_address = p_araddr;
        s.ar_count   = (p_arlen + 1);
        s.ar_left    = s.ar_count;
        s.ar_size    = p_arsize;
        s.ar_burst   = p_arburst;
        s.ar_ident   = p_arid;
        s.ar_bad     = 0;
        if ((!burst_ok(p_araddr, s.ar_count, p_arsize, p_arburst, p_arlock))) begin
          s.ar_bad = 1;
        end
      end

      // Service one write beat, checking WLAST and byte strobes before register access.
      if (((s.aw_active == 1) && (s.w_pending == 1))) begin
        expected = 0;
        if ((s.aw_left == 1)) begin
          expected = 1;
        end
        mask = lanes(s.aw_address, s.aw_size);
        if (((s.w_last != expected) || (iand(s.w_mask, (15 - mask)) != 0))) begin
          if ((s.aw_error < RESP_SLVERR)) begin
            s.aw_error = RESP_SLVERR;
          end
        end else begin
          if ((s.aw_bad == 0)) begin
            // Use the strobes latched with the pending write beat.
            access_reg(s, s.aw_address, 1, s.w_value, s.w_mask, res);
            if ((res.err > s.aw_error)) begin
              s.aw_error = res.err;
            end
          end
        end
        s.w_pending = 0;
        s.aw_left   = (s.aw_left - 1);
        if (((expected == 1) || (s.w_last == 1))) begin
          s.b_pending = 1;
          s.b_ident   = s.aw_ident;
          s.b_error   = s.aw_error;
          s.aw_active = 0;
        end else begin
          s.aw_address = burst_next(s.aw_address, s.aw_count, s.aw_size, s.aw_burst);  // Next beat.
        end
      end else begin
        // Fill a free R response slot when the register port is available.
        if (((s.ar_active == 1) && (s.r_pending == 0))) begin
          s.r_value = word(0);
          s.r_error = RESP_SLVERR;
          if ((s.ar_bad == 0)) begin
            // Recompute enabled lanes at the current read address.
            access_reg(s, s.ar_address, 0, word(0), lanes(s.ar_address, s.ar_size), res);
            s.r_value = res.data;
            s.r_error = res.err;
          end
          s.r_ident   = s.ar_ident;
          s.r_pending = 1;
          s.r_last    = 0;
          s.ar_left   = (s.ar_left - 1);
          if ((s.ar_left == 0)) begin
            s.r_last    = 1;
            s.ar_active = 0;
          end else begin
            s.ar_address = burst_next(s.ar_address, s.ar_count, s.ar_size, s.ar_burst);  // Next beat.
          end
        end
      end

      // Sample GPIO inputs and latch trigger status independently of the bus.
      tick_gpio(s, current_state, gpio_i);
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    irq_o      = (p_irq != 0);
    awready    = (p_awready != 0);
    wready     = (p_wready != 0);
    bid        = p_bid[ID_WIDTH-1:0];
    bresp      = p_bresp[2-1:0];
    bvalid     = (p_bvalid != 0);
    arready    = (p_arready != 0);
    rid        = p_rid[ID_WIDTH-1:0];
    rdata      = p_rdata;
    rresp      = p_rresp[2-1:0];
    rlast      = (p_rlast != 0);
    rvalid     = (p_rvalid != 0);
  end

  // Commit the next state on the clock edge and apply the interface reset.
  always_ff @(posedge aclk or negedge aresetn) begin : p_update_state
    if (aresetn == 1'b0) current_state <= reset_state();
    else current_state <= next_state;
  end
endmodule
