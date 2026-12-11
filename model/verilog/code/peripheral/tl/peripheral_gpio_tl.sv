// Register-mapped GPIO reference model for TileLink UL.
// The pad input is sampled in the bus clock domain.

module peripheral_gpio_tl #(
    parameter int GPIO_WIDTH = 32,
    parameter int SOURCE_WIDTH       = 4,
    parameter logic [31:0] BASE_ADDR = 32'h00000000
) (
    input logic clk,
    input logic rst,

    // Level interrupt from enabled trigger status bits.
    output logic irq_o,

    // TileLink request channel (A).
    input logic a_valid,
    output logic a_ready,
    input logic [2:0] a_opcode,
    input logic [2:0] a_param,
    input logic [2:0] a_size,
    input logic [SOURCE_WIDTH - 1:0] a_source,
    input logic [31:0] a_address,
    input logic [3:0] a_mask,
    input logic [31:0] a_data,
    input logic a_corrupt,

    // TileLink response channel (D).
    output logic d_valid,
    input logic d_ready,
    output logic [2:0] d_opcode,
    output logic [1:0] d_param,
    output logic [2:0] d_size,
    output logic [SOURCE_WIDTH - 1:0] d_source,
    output logic d_sink,
    output logic d_denied,
    output logic [31:0] d_data,
    output logic d_corrupt,

    // Connect gpio_i to the pad, and use gpio_oe to gate the pad driver.
    input  logic [GPIO_WIDTH-1:0] gpio_i,
    output logic [GPIO_WIDTH-1:0] gpio_o,
    output logic [GPIO_WIDTH-1:0] gpio_oe
);
    typedef logic [31:0] word_t;
    typedef logic [GPIO_WIDTH-1:0] pins_t;
    localparam int WINDOW_SIZE = 36;

    // Byte offsets from BASE_ADDR. Each bit controls the pin with the same index.
    // Bits above GPIO_WIDTH read zero and ignore writes.
    localparam int REG_MODE      =  0;  // R/W: 0 push-pull, 1 open-drain.
    localparam int REG_DIRECTION =  4;  // R/W: 0 input, 1 output.
    localparam int REG_OUTPUT    =  8;  // R/W: output latch.
    localparam int REG_INPUT     = 12;  // R: synchronized pin levels.
    localparam int REG_TR_TYPE   = 16;  // R/W: 0 level, 1 edge.
    localparam int REG_TR_LVL0   = 20;  // R/W: low level or falling edge.
    localparam int REG_TR_LVL1   = 24;  // R/W: high level or rising edge.
    localparam int REG_TR_STAT   = 28;  // R/W1C: sticky trigger status.
    localparam int REG_IRQ_ENA   = 32;  // R/W: interrupt output mask.

    localparam int RESP_OKAY   = 0;
    localparam int RESP_SLVERR = 2;
    localparam int RESP_DECERR = 3;

    typedef struct packed {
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
        // Buffered TileLink D-channel response.
        logic signed [31:0] d_pending;
        logic signed [31:0] d_op;
        logic signed [31:0] d_sz;
        logic signed [31:0] d_src;
        logic signed [31:0] d_error;
        word_t d_value;
        logic signed [31:0] d_bad;
    } state_t;

    typedef struct packed {
        word_t data;
        int err;
    } result_t;

    // Bus protocol encodings.
    localparam int TL_PUT_FULL        = 0;
    localparam int TL_PUT_PARTIAL     = 1;
    localparam int TL_GET             = 4;
    localparam int TL_ACCESS_ACK      = 0;
    localparam int TL_ACCESS_ACK_DATA = 1;

    function automatic word_t word(input int n);
        return word_t'(n);
    endfunction

    function automatic word_t shl(input word_t v, input int n);
        return v << n;
    endfunction

    function automatic int pow2(input int n);
        return 32'd1 << n;
    endfunction

    function automatic int field(input word_t v, input int lo, input int width);
        return int'((v >> lo) & ((32'h1 << width) - 1));
    endfunction

    function automatic int bitval(input int n, input int k);
        return (n >> k) & 1;
    endfunction

    function automatic bit has(input int n, input int k);
        return bitval(n, k) == 1;
    endfunction

    function automatic word_t byte_mask(input int m);
        word_t v;
        v = word(0);
        for (int k = 0; k < 4; k++) begin
            if (has(m, k)) begin
                v = (v | shl(word(255), (8 * k)));
            end
        end
        return v;
    endfunction

    function automatic int iand(input int a, b);
        return a & b;
    endfunction

    function automatic int lanes(input word_t addr, input int size);
        int lo;
        int n;
        if (((size < 0) || (size > 2))) begin
            return 0;
        end
        lo = field(addr, 0, 2);
        n = pow2(size);
        if ((iand(lo, (n - 1)) != 0)) begin
            return 0;
        end
        return ((pow2(n) - 1) * pow2(lo));
    endfunction

    // The configuration check prevents address-space wrap in the register window.
    function automatic int decode(input word_t addr);
        word_t delta;
        delta = addr - BASE_ADDR;
        if (delta >= word(WINDOW_SIZE))
            return -1;
        return int'(delta & 32'hFFFFFFFC);
    endfunction

    function automatic bit irq_active(input state_t s);
        return |(s.pending_events & s.irq_enable);
    endfunction

    function automatic word_t peek_reg(input state_t s, input int offset);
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
    task automatic access_reg(
        inout state_t s,
        input word_t addr,
        input int wr,
        input word_t data,
        input int mask,
        output result_t result
    );
        int offset;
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
            result.data = peek_reg(s, offset) & enabled;
            return;
        end
        if (mask == 0)
            return;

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
    task automatic tick_gpio(inout state_t s, input state_t current, input pins_t pad);
        pins_t low_match, high_match;
        s.sync_first = pad;
        s.sync_level = current.sync_first;
        s.previous_level = current.sync_level;
        low_match = ~current.sync_level & (~current.trigger_edge | current.previous_level);
        high_match = current.sync_level & (~current.trigger_edge | ~current.previous_level);
        s.pending_events = s.pending_events | (current.trigger_low & low_match) | (current.trigger_high & high_match);
    endtask

    function automatic state_t reset_state();
        return '0;
    endfunction

    state_t q, next_state;

    // Validate the complete GPIO register window.
    initial begin
        assert (BASE_ADDR[1:0] == 2'b00)
            else $fatal(1, "BASE_ADDR must be word aligned");
        assert (33'(BASE_ADDR) + 33'(WINDOW_SIZE) <= 33'h100000000)
            else $fatal(1, "GPIO register window exceeds the address space");
        assert (SOURCE_WIDTH >= 1 && SOURCE_WIDTH <= 16)
            else $fatal(1, "SOURCE_WIDTH must be between 1 and 16");
    end

    // In open-drain mode, output zero drives low and output one releases the pin.
    // Reset disables every driver, including on the synchronous-reset interface.
    assign gpio_o  = (rst == 1'b0) ? (q.out_latch & ~q.mode) : '0;
    assign gpio_oe = (rst == 1'b0) ? (q.direction & ~(q.mode & q.out_latch)) : '0;

    // Drive bus and interrupt outputs and compute the next state from the current clock cycle.
    always_comb begin : next_logic
        state_t s;
        result_t res;
        int mask;
        bit valid;
        int p_rst;
        int p_irq;
        int p_a_valid;
        int p_a_ready;
        int p_a_opcode;
        int p_a_param;
        int p_a_size;
        int p_a_source;
        word_t p_a_address;
        int p_a_mask;
        word_t p_a_data;
        int p_a_corrupt;
        int p_d_valid;
        int p_d_ready;
        int p_d_opcode;
        int p_d_param;
        int p_d_size;
        int p_d_source;
        int p_d_sink;
        int p_d_denied;
        word_t p_d_data;
        int p_d_corrupt;

        p_rst = int'(rst);
        p_irq = 0;
        p_a_valid = int'(a_valid);
        p_a_ready = 0;
        p_a_opcode = int'(a_opcode);
        p_a_param = int'(a_param);
        p_a_size = int'(a_size);
        p_a_source = int'(a_source);
        p_a_address = a_address;
        p_a_mask = int'(a_mask);
        p_a_data = a_data;
        p_a_corrupt = int'(a_corrupt);
        p_d_valid = 0;
        p_d_ready = int'(d_ready);
        p_d_opcode = 0;
        p_d_param = 0;
        p_d_size = 0;
        p_d_source = 0;
        p_d_sink = 0;
        p_d_denied = 0;
        p_d_data = word(0);
        p_d_corrupt = 0;
        s = q;
        res.data = word(0);
        res.err = RESP_OKAY;
        if ((p_rst == 1)) begin
            s = reset_state();
        end else begin
            p_irq = int'(irq_active(s));

            // Buffer one D-channel response and keep it stable under backpressure.
            if ((s.d_pending == 0)) begin
                p_a_ready = 1;
            end
            p_d_valid = s.d_pending;
            p_d_opcode = s.d_op;
            p_d_size = s.d_sz;
            p_d_source = s.d_src;
            p_d_denied = s.d_error;
            p_d_data = s.d_value;
            p_d_corrupt = s.d_bad;
            if (((p_d_valid == 1) && (p_d_ready == 1))) begin
                s.d_pending = 0;
            end

            // Check request opcode, size, alignment, byte mask, and integrity before access.
            if (((p_a_valid == 1) && (p_a_ready == 1))) begin
                mask = lanes(p_a_address, p_a_size);
                valid = ((mask != 0) && (p_a_param == 0) && (p_a_corrupt == 0));
                s.d_op = TL_ACCESS_ACK;
                if ((p_a_opcode == TL_GET)) begin
                    s.d_op = TL_ACCESS_ACK_DATA;
                end
                if (((p_a_opcode == TL_GET) || (p_a_opcode == TL_PUT_FULL))) begin
                    if ((p_a_mask != mask)) begin
                        valid = 1'b0;
                    end
                end else begin
                    if ((p_a_opcode == TL_PUT_PARTIAL)) begin
                        if ((iand(p_a_mask, (15 - mask)) != 0)) begin
                            valid = 1'b0;
                        end
                    end else begin
                        valid = 1'b0;
                    end
                end
                res.err = RESP_SLVERR;
                res.data = word(0);
                if (valid) begin
                    if ((p_a_opcode == TL_GET)) begin
                        access_reg(s, p_a_address, 0, word(0), mask, res);
                    end else begin
                        access_reg(s, p_a_address, 1, p_a_data, p_a_mask, res);
                    end
                end

                // Save the response and mark failed GET data as corrupt.
                s.d_pending = 1;
                s.d_sz = p_a_size;
                s.d_src = p_a_source;
                s.d_value = res.data;
                s.d_error = 0;
                s.d_bad = 0;
                if ((res.err != RESP_OKAY)) begin
                    s.d_error = 1;
                    if ((p_a_opcode == TL_GET)) begin
                        s.d_bad = 1;
                    end
                end
            end

            // Sample GPIO inputs and latch trigger status independently of the bus.
            tick_gpio(s, q, gpio_i);
        end

        // Publish the updated state and interface outputs.
        next_state = s;
        irq_o = (p_irq != 0);
        a_ready = (p_a_ready != 0);
        d_valid = (p_d_valid != 0);
        d_opcode = p_d_opcode[3 - 1:0];
        d_param = p_d_param[2 - 1:0];
        d_size = p_d_size[3 - 1:0];
        d_source = p_d_source[SOURCE_WIDTH - 1:0];
        d_sink = (p_d_sink != 0);
        d_denied = (p_d_denied != 0);
        d_data = p_d_data;
        d_corrupt = (p_d_corrupt != 0);
    end

    // Commit the next state on the clock edge and apply the interface reset.
    always_ff @(posedge clk or posedge rst) begin
        if (rst == 1'b1)
            q <= reset_state();
        else
            q <= next_state;
    end
endmodule
