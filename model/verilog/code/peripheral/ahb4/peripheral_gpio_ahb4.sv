// Register-mapped GPIO reference model for AHB4.
// The pad input is sampled in the bus clock domain.
// State updates on rising hclk edges with asynchronous active-low reset on hresetn.
module peripheral_gpio_ahb4 #(
  // Configure the register window and interface.
  parameter int          GPIO_WIDTH = 32,
  parameter logic [31:0] BASE_ADDR  = 32'h00000000
) (
  // AHB4 clock, reset and bus signals.
  input logic hclk,
  input logic hresetn,

  // Level interrupt from enabled trigger status bits.
  output logic irq_o,

  // AHB4 address and control phase.
  input logic        hsel,
  input logic [31:0] haddr,
  input logic [ 1:0] htrans,
  input logic        hwrite,
  input logic [ 2:0] hsize,
  input logic [ 2:0] hburst,
  input logic [ 3:0] hprot,
  input logic        hmastlock,

  // AHB4 data phase and response.
  input  logic [31:0] hwdata,
  input  logic        hready,
  output logic [31:0] hrdata,
  output logic        hreadyout,
  output logic        hresp,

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
  localparam int HTRANS_NONSEQ = 2;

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
    // Saved AHB4 address phase and error response state.
    logic signed [31:0] pending;
    word_t address;
    logic signed [31:0] wr;
    logic signed [31:0] size;
    logic signed [31:0] error_phase;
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
  end

  // In open-drain mode, output zero drives low and output one releases the pin.
  // Reset disables every driver, including on the synchronous-reset interface.
  assign gpio_o = (hresetn == 1'b1) ? (current_state.out_latch & ~current_state.mode) : '0;
  assign gpio_oe = (hresetn == 1'b1) ? (current_state.direction & ~(current_state.mode & current_state.out_latch)) : '0;

  // Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  always_comb begin : p_next_logic
    // Working copy of the state and intermediate bus values for this cycle.
    state_t  s;
    result_t res;
    state_t  trial;
    int      mask;
    int      p_hresetn;
    int      p_irq;
    int      p_hsel;
    word_t   p_haddr;
    int      p_htrans;
    int      p_hwrite;
    int      p_hsize;
    int      p_hburst;
    int      p_hprot;
    int      p_hmastlock;
    word_t   p_hwdata;
    int      p_hready;
    word_t   p_hrdata;
    int      p_hreadyout;
    int      p_hresp;

    p_hresetn   = int'(hresetn);
    p_irq       = 0;
    p_hsel      = int'(hsel);
    p_haddr     = haddr;
    p_htrans    = int'(htrans);
    p_hwrite    = int'(hwrite);
    p_hsize     = int'(hsize);
    p_hburst    = int'(hburst);
    p_hprot     = int'(hprot);
    p_hmastlock = int'(hmastlock);
    p_hwdata    = hwdata;
    p_hready    = int'(hready);
    p_hrdata    = word(0);
    p_hreadyout = 0;
    p_hresp     = 0;
    s           = current_state;
    res.data    = word(0);
    res.err     = RESP_OKAY;
    if ((p_hresetn == 0)) begin
      s = reset_state();
    end else begin
      p_irq = int'(irq_active(s));

      // The address phase is pipelined; write data belongs to the saved address phase.
      // The master generates burst addresses; protection and lock arbitration are external.
      p_hreadyout = 1;
      if ((s.pending == 1)) begin
        // Complete the second cycle of the AHB4 error response.
        if ((s.error_phase == 1)) begin
          p_hresp = 1;
          if ((p_hready == 1)) begin
            s.pending     = 0;
            s.error_phase = 0;
          end
        end else begin
          // Stage register side effects until HREADY completes the data phase.
          trial    = s;
          mask     = lanes(s.address, s.size);
          res.err  = RESP_SLVERR;
          res.data = word(0);
          if ((mask != 0)) begin
            // Apply the transfer to a temporary copy before committing state.
            access_reg(trial, s.address, s.wr, p_hwdata, mask, res);
          end
          if ((res.err != RESP_OKAY)) begin
            p_hresp       = 1;
            p_hreadyout   = 0;
            s.error_phase = 1;
          end else begin
            p_hrdata = res.data;
            if ((p_hready == 1)) begin
              s         = trial;
              s.pending = 0;
            end
          end
        end
      end

      // Capture the next selected NONSEQ or SEQ address phase.
      if (((p_hready == 1) && (p_hreadyout == 1) && (p_hsel == 1) && (p_htrans >= HTRANS_NONSEQ))) begin
        s.pending     = 1;
        s.address     = p_haddr;
        s.wr          = p_hwrite;
        s.size        = p_hsize;
        s.error_phase = 0;
      end

      // Sample GPIO inputs and latch trigger status independently of the bus.
      tick_gpio(s, current_state, gpio_i);
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    irq_o      = (p_irq != 0);
    hrdata     = p_hrdata;
    hreadyout  = (p_hreadyout != 0);
    hresp      = (p_hresp != 0);
  end

  // Commit the next state on the clock edge and apply the interface reset.
  always_ff @(posedge hclk or negedge hresetn) begin : p_update_state
    if (hresetn == 1'b0) current_state <= reset_state();
    else current_state <= next_state;
  end
endmodule
