// Register-mapped GPIO reference model for APB4.
// The pad input is sampled in the bus clock domain.
// State updates on rising pclk edges with asynchronous active-low reset on presetn.
module peripheral_gpio_apb4 #(
  // Configure the register window and interface.
  parameter int          GPIO_WIDTH = 32,
  parameter logic [31:0] BASE_ADDR  = 32'h00000000
) (
  // APB4 clock, reset and bus signals.
  input logic pclk,
  input logic presetn,

  // Level interrupt from enabled trigger status bits.
  output logic irq_o,

  // APB4 bus interface.
  input  logic        psel,
  input  logic        penable,
  input  logic [31:0] paddr,
  input  logic        pwrite,
  input  logic [ 2:0] pprot,
  input  logic [31:0] pwdata,
  input  logic [ 3:0] pstrb,
  output logic [31:0] prdata,
  output logic        pready,
  output logic        pslverr,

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
    // Saved APB4 setup phase and byte strobes.
    logic signed [31:0] setup;
    word_t address;
    logic signed [31:0] wr;
    word_t value;
    logic signed [31:0] mask;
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
  assign gpio_o = (presetn == 1'b1) ? (current_state.out_latch & ~current_state.mode) : '0;
  assign gpio_oe = (presetn == 1'b1) ? (current_state.direction & ~(current_state.mode & current_state.out_latch)) : '0;

  // Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  always_comb begin : p_next_logic
    // Working copy of the state and intermediate bus values for this cycle.
    state_t  s;
    result_t res;
    int      mask;
    int      p_presetn;
    int      p_irq;
    int      p_psel;
    int      p_penable;
    word_t   p_paddr;
    int      p_pwrite;
    int      p_pprot;
    word_t   p_pwdata;
    int      p_pstrb;
    word_t   p_prdata;
    int      p_pready;
    int      p_pslverr;

    p_presetn = int'(presetn);
    p_irq     = 0;
    p_psel    = int'(psel);
    p_penable = int'(penable);
    p_paddr   = paddr;
    p_pwrite  = int'(pwrite);
    p_pprot   = int'(pprot);
    p_pwdata  = pwdata;
    p_pstrb   = int'(pstrb);
    p_prdata  = word(0);
    p_pready  = 0;
    p_pslverr = 0;
    s         = current_state;
    res.data  = word(0);
    res.err   = RESP_OKAY;
    if ((p_presetn == 0)) begin
      s = reset_state();
    end else begin
      p_irq = int'(irq_active(s));

      // Capture SETUP and commit only in the ACCESS phase.
      // PPROT is accepted without enforcing an access policy.
      if ((p_psel == 0)) begin
        s.setup = 0;
      end else begin
        if ((p_penable == 0)) begin
          s.setup   = 1;
          s.address = p_paddr;
          s.wr      = p_pwrite;
          s.value   = p_pwdata;
          s.mask    = p_pstrb;
        end else begin
          // Complete ACCESS from the saved SETUP values and return any access error.
          p_pready = 1;
          if (((s.setup == 0) || (lanes(s.address, 2) == 0))) begin
            p_pslverr = 1;
          end else begin
            mask = s.mask;
            if ((s.wr == 0)) begin
              mask = 15;
            end
            // Route the selected byte lanes to the GPIO register bank.
            access_reg(s, s.address, s.wr, s.value, mask, res);
            p_prdata = res.data;
            if ((res.err != RESP_OKAY)) begin
              p_pslverr = 1;
            end
          end
          s.setup = 0;
        end
      end

      // Sample GPIO inputs and latch trigger status independently of the bus.
      tick_gpio(s, current_state, gpio_i);
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    irq_o      = (p_irq != 0);
    prdata     = p_prdata;
    pready     = (p_pready != 0);
    pslverr    = (p_pslverr != 0);
  end

  // Commit the next state on the clock edge and apply the interface reset.
  always_ff @(posedge pclk or negedge presetn) begin : p_update_state
    if (presetn == 1'b0) current_state <= reset_state();
    else current_state <= next_state;
  end
endmodule
