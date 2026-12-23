// TileLink UL bus functional model with a ready/valid command interface.
// Submit one command at a time. REQ_ADDR is a byte address and REQ_SIZE is log2(bytes).
// Request and response data are right justified. The model selects the bus byte lanes.
// Hold REQ_VALID and its payload until REQ_READY. Hold the response until RESP_READY.
// Response codes: 0 = OK, 1 = invalid command or protocol response, 2 = target error,
// 3 = AXI decode error. The model waits for bus completion or an explicit reset.
// The bus pins can connect to the optional reference target included below.
// TileLink commands generate one A beat and expect one D response.
module peripheral_dbg_tl #(
  // Configure the command interface for the connected bus.
  parameter int SOURCE_WIDTH = 4
) (
  // Sample commands on the rising edge of clk with synchronous active-high reset.
  input logic clk,
  input logic rst,

  // Host command and response channels.
  input  logic                    req_valid,
  output logic                    req_ready,
  input  logic                    req_write,
  input  logic [            31:0] req_addr,
  input  logic [             1:0] req_size,
  input  logic [            31:0] req_wdata,
  output logic                    resp_valid,
  input  logic                    resp_ready,
  output logic [             1:0] resp_code,
  output logic [            31:0] resp_rdata,
  input  logic [SOURCE_WIDTH-1:0] req_source,

  // Bus master interface, connected to the selected target.
  output logic                    a_valid,
  input  logic                    a_ready,
  output logic [             2:0] a_opcode,
  output logic [             2:0] a_param,
  output logic [             2:0] a_size,
  output logic [SOURCE_WIDTH-1:0] a_source,
  output logic [            31:0] a_address,
  output logic [             3:0] a_mask,
  output logic [            31:0] a_data,
  output logic                    a_corrupt,
  input  logic                    d_valid,
  output logic                    d_ready,
  input  logic [             2:0] d_opcode,
  input  logic [             1:0] d_param,
  input  logic [             2:0] d_size,
  input  logic [SOURCE_WIDTH-1:0] d_source,
  input  logic                    d_sink,
  input  logic                    d_denied,
  input  logic [            31:0] d_data,
  input  logic                    d_corrupt
);

  // Command response codes reported to the host.
  localparam logic [1:0] OKAY = 2'd0;
  localparam logic [1:0] PROTOCOL = 2'd1;
  localparam logic [1:0] TARGET_ERROR = 2'd2;

  // A transfer carries up to four bytes.
  typedef logic [31:0] word_t;
  // Phases from command acceptance through response delivery.
  typedef enum int {
    STATE_IDLE,
    STATE_RESPONSE,
    STATE_SEND_A,
    STATE_WAIT_D
  } state_t;

  // Phase of the outstanding command.
  state_t                    state;
  // Latched request fields and response values.
  logic   [          32-1:0] address;
  logic   [           2-1:0] size_code;
  logic   [          32-1:0] payload;
  logic   [           4-1:0] strobe;
  logic   [           2-1:0] response_code;
  logic   [          32-1:0] response_data;
  logic                      write_request;
  logic   [SOURCE_WIDTH-1:0] request_id;

  // Translate the abstract transfer size and byte address to bus byte enables.
  function automatic logic [3:0] select_lanes(input logic [1:0] size,  // Log2 of byte count
                                              input word_t addr  // Byte address
                                                );
    case (size)
      0:       return 4'b0001 << addr[1:0];
      1:       return 4'b0011 << addr[1:0];
      2:       return 4'b1111;
      default: return 4'b0000;
    endcase
  endfunction

  // Mask the right-justified payload to the selected transfer size.
  function automatic word_t data_mask(
    input logic [1:0] size  // Log2 of byte count
      );
    case (size)
      0:       return 32'h000000FF;
      1:       return 32'h0000FFFF;
      default: return 32'hFFFFFFFF;
    endcase
  endfunction

  // Move the addressed byte lanes to the low end of the response.
  function automatic word_t unpack_data(input word_t data,  // Bus payload
                                        input word_t addr,  // Byte address
                                        input logic [1:0] size  // Log2 of byte count
                                          );
    return (data >> {addr[1:0], 3'b000}) & data_mask(size);
  endfunction

  // Reject invalid sizes, unaligned addresses and excess write data.
  function automatic logic valid_command(input word_t addr,  // Byte address
                                         input word_t data,  // Bus payload
                                         input logic [1:0] size,  // Log2 of byte count
                                         input logic wr  // Write request
                                           );
    return size != 2'b11 && (size != 2'b01 || !addr[0]) && (size != 2'b10 || addr[1:0] == 2'b00) &&
      (!wr || (data & ~data_mask(size)) == 0);
  endfunction

  // Check the bus configuration before the first transaction.
  initial begin : p_check_configuration
    a_source_width :
    assert (SOURCE_WIDTH >= 1 && SOURCE_WIDTH <= 16)
    else $fatal(1, "SOURCE_WIDTH must be between 1 and 16");
  end

  // Derive bus outputs from the latched command and the current handshake phase.
  always_comb begin : p_drive_bus
    req_ready  = '0;
    resp_valid = '0;
    resp_code  = '0;
    resp_rdata = '0;
    a_valid    = '0;
    a_opcode   = '0;
    a_param    = '0;
    a_size     = '0;
    a_source   = '0;
    a_address  = '0;
    a_mask     = '0;
    a_data     = '0;
    a_corrupt  = '0;
    d_ready    = '0;

    if ((rst == 1'd0)) begin
      case (state)
        STATE_IDLE: begin
          req_ready = 1'd1;
        end
        STATE_RESPONSE: begin
          resp_valid = 1'd1;
          resp_code  = response_code;
          resp_rdata = response_data;
        end
        STATE_SEND_A: begin
          a_valid   = 1'd1;
          a_size    = {1'b0, size_code};
          a_source  = request_id;
          a_address = address;
          a_mask    = strobe;
          a_data    = payload;
          if ((write_request == 1'd0)) begin
            a_opcode = 3'd4;
          end
        end
        STATE_WAIT_D: begin
          d_ready = 1'd1;
        end
      endcase
    end
  end

  // Latch an accepted command once and retain its response until consumed.
  always_ff @(posedge clk) begin : p_command_state
    if ((rst == 1'd1)) begin
      state         <= STATE_IDLE;
      address       <= 32'd0;
      size_code     <= 2'd0;
      payload       <= 32'd0;
      strobe        <= 4'd0;
      response_code <= OKAY;
      response_data <= 32'd0;
      write_request <= 1'd0;
      request_id    <= SOURCE_WIDTH'(0);
    end else begin
      case (state)
        STATE_IDLE: begin
          if ((req_valid == 1'd1)) begin
            if (valid_command(req_addr, req_wdata, req_size, req_write)) begin
              address       <= req_addr;
              size_code     <= req_size;
              payload       <= req_wdata << {req_addr[1:0], 3'b000};
              strobe        <= select_lanes(req_size, req_addr);
              write_request <= req_write;
              request_id    <= req_source;
              state         <= STATE_SEND_A;
            end else begin
              response_code <= PROTOCOL;
              response_data <= '0;
              state         <= STATE_RESPONSE;
            end
          end
        end
        STATE_RESPONSE: begin
          if ((resp_ready == 1'd1)) begin
            state <= STATE_IDLE;
          end
        end
        STATE_SEND_A: begin
          if ((a_ready == 1'd1)) begin
            state <= STATE_WAIT_D;
          end
        end
        STATE_WAIT_D: begin
          if ((d_valid == 1'd1)) begin
            if (((d_source != request_id) || (d_size != {1'b0, size_code}) ||
                 ((write_request == 1'd1) && (d_opcode != 3'd0)) ||
                 ((write_request == 1'd0) && (d_opcode != 3'd1)))) begin
              response_code <= PROTOCOL;
              response_data <= '0;
              state         <= STATE_RESPONSE;
            end else begin
              if (((d_denied == 1'd1) || (d_corrupt == 1'd1))) begin
                response_code <= TARGET_ERROR;
                response_data <= '0;
                state         <= STATE_RESPONSE;
              end else begin
                if ((write_request == 1'd1)) begin
                  response_code <= OKAY;
                  response_data <= '0;
                  state         <= STATE_RESPONSE;
                end else begin
                  response_code <= OKAY;
                  response_data <= unpack_data(d_data, address, size_code);
                  state         <= STATE_RESPONSE;
                end
              end
            end
          end
        end
      endcase
    end
  end
endmodule

// Optional TileLink UL reference target for the BFM.
// The default window contains eight 32-bit registers. Reset clears their contents.
// The target decodes byte addresses within its configured window.
// Model a byte-enabled TileLink target backed by resettable word storage.
module peripheral_bfm_target_tl #(
  // Configure the register window and interface.
  parameter int          DEPTH_WORDS  = 8,
  parameter int          SOURCE_WIDTH = 4,
  parameter logic [31:0] BASE_ADDR    = 32'h00000000
) (
  // Target clock and active-high reset.
  input logic clk,
  input logic rst,

  // TileLink request channel (A).
  input  logic                      a_valid,
  output logic                      a_ready,
  input  logic [               2:0] a_opcode,
  input  logic [               2:0] a_param,
  input  logic [               2:0] a_size,
  input  logic [SOURCE_WIDTH - 1:0] a_source,
  input  logic [              31:0] a_address,
  input  logic [               3:0] a_mask,
  input  logic [              31:0] a_data,
  input  logic                      a_corrupt,

  // TileLink response channel (D).
  output logic                      d_valid,
  input  logic                      d_ready,
  output logic [               2:0] d_opcode,
  output logic [               1:0] d_param,
  output logic [               2:0] d_size,
  output logic [SOURCE_WIDTH - 1:0] d_source,
  output logic                      d_sink,
  output logic                      d_denied,
  output logic [              31:0] d_data,
  output logic                      d_corrupt
);
  // Size of the decoded address window in bytes.
  localparam int WINDOW_SIZE = DEPTH_WORDS * 4;

  // Status encodings returned by the access task.
  localparam int RESP_OKAY = 0;
  localparam int RESP_SLVERR = 2;
  localparam int RESP_DECERR = 3;

  // Bus protocol encodings.
  localparam int OPCODE_TL_PUT_FULL = 0;
  localparam int OPCODE_TL_PUT_PARTIAL = 1;
  localparam int OPCODE_TL_GET = 4;
  localparam int OPCODE_TL_ACCESS_ACK = 0;
  localparam int OPCODE_TL_ACCESS_ACK_DATA = 1;

  // Unsigned bus data and byte addresses.
  typedef logic [31:0] word_t;
  // One word per decoded memory location.
  typedef word_t ram_t[0:DEPTH_WORDS-1];

  // State retained across bus cycles.
  typedef struct packed {
    // One staged write. A bus adapter commits it only when the transfer completes.
    int write_index;
    int write_mask;
    word_t write_data;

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

  // Read payload and completion status from one register access.
  typedef struct packed {
    // Read data and error code reported to the bus adapter.
    word_t data;
    int err;
  } result_t;

  // The reference register bank is cleared by the bus clock during reset.
  ram_t ram;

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

  // Decode byte addresses inside the exact memory window, even for a non-power-of-two depth.
  // The base-address check prevents address-space wrap in the decoded window.
  function automatic int decode(
    input word_t addr  // Byte address
      );
    // Unsigned displacement from the start of the window.
    word_t delta;
    delta = addr - BASE_ADDR;
    if (delta >= word(WINDOW_SIZE)) return -1;
    return int'(delta >> 2);
  endfunction

  // Service one read or stage one byte-enabled write to the single memory port.
  // The bus adapter separately checks protocol-specific alignment and strobes.
  task automatic access_ram(inout state_t s,  // Staged memory operation
                            const ref ram_t CONTENTS,  // Current bank contents
                            input word_t addr,  // Byte address
                            input int wr,  // Write request
                            input word_t data,  // Bus payload
                            input int mask,  // Byte enables
                            output result_t result  // Read data and completion code
                              );
    // Word index after address validation.
    int index;
    result = '{data: '0, err: RESP_OKAY};
    index  = decode(addr);
    if (index < 0) result.err = RESP_DECERR;
    else if (wr == 0) result.data = CONTENTS[index] & byte_mask(mask);
    else begin
      s.write_index = index;
      s.write_mask  = mask;
      s.write_data  = data;
    end
  endtask

  // Return the initial register and protocol state.
  function automatic state_t reset_state();
    return '0;
  endfunction

  // Validate the complete RAM window.
  initial begin : p_check_configuration
    a_base_alignment :
    assert (BASE_ADDR[1:0] == 2'b00)
    else $fatal(1, "BASE_ADDR must be word aligned");
    a_window_bounds :
    assert (33'(BASE_ADDR) + 33'(WINDOW_SIZE) <= 33'h100000000)
    else $fatal(1, "RAM window exceeds the address space");
    a_source_width :
    assert (SOURCE_WIDTH >= 1 && SOURCE_WIDTH <= 16)
    else $fatal(1, "SOURCE_WIDTH must be between 1 and 16");
  end

  // Commit only the selected lanes at the clock edge. Read data is captured
  // by the bus adapter where the protocol requires a buffered response.
  always_ff @(posedge clk) begin : p_memory_write
    if (rst == 1'b1) begin
      for (int index = 0; index < DEPTH_WORDS; index++) ram[index] <= '0;
    end else begin
      for (int lane = 0; lane < 4; lane++) begin
        if (has(next_state.write_mask, lane))
          ram[next_state.write_index][8*lane+:8] <= next_state.write_data[8*lane+:8];
      end
    end
  end

  // Drive bus outputs and compute the next state from the current clock cycle.
  always_comb begin : p_next_logic
    // Working copy of the state and intermediate bus values for this cycle.
    state_t  s;
    result_t res;
    int      mask;
    bit      valid;
    int      p_rst;
    int      p_a_valid;
    int      p_a_ready;
    int      p_a_opcode;
    int      p_a_param;
    int      p_a_size;
    int      p_a_source;
    word_t   p_a_address;
    int      p_a_mask;
    word_t   p_a_data;
    int      p_a_corrupt;
    int      p_d_valid;
    int      p_d_ready;
    int      p_d_opcode;
    int      p_d_param;
    int      p_d_size;
    int      p_d_source;
    int      p_d_sink;
    int      p_d_denied;
    word_t   p_d_data;
    int      p_d_corrupt;

    p_rst        = int'(rst);
    p_a_valid    = int'(a_valid);
    p_a_ready    = 0;
    p_a_opcode   = int'(a_opcode);
    p_a_param    = int'(a_param);
    p_a_size     = int'(a_size);
    p_a_source   = int'(a_source);
    p_a_address  = a_address;
    p_a_mask     = int'(a_mask);
    p_a_data     = a_data;
    p_a_corrupt  = int'(a_corrupt);
    p_d_valid    = 0;
    p_d_ready    = int'(d_ready);
    p_d_opcode   = 0;
    p_d_param    = 0;
    p_d_size     = 0;
    p_d_source   = 0;
    p_d_sink     = 0;
    p_d_denied   = 0;
    p_d_data     = word(0);
    p_d_corrupt  = 0;
    s            = current_state;
    s.write_mask = 0;
    res.data     = word(0);
    res.err      = RESP_OKAY;
    if ((p_rst == 1)) begin
      s = reset_state();
    end else begin

      // Buffer one D-channel response and keep it stable under backpressure.
      if ((s.d_pending == 0)) begin
        p_a_ready = 1;
      end
      p_d_valid   = s.d_pending;
      p_d_opcode  = s.d_op;
      p_d_size    = s.d_sz;
      p_d_source  = s.d_src;
      p_d_denied  = s.d_error;
      p_d_data    = s.d_value;
      p_d_corrupt = s.d_bad;
      if (((p_d_valid == 1) && (p_d_ready == 1))) begin
        s.d_pending = 0;
      end

      // Check request opcode, size, alignment, byte mask, and integrity before access.
      if (((p_a_valid == 1) && (p_a_ready == 1))) begin
        mask   = lanes(p_a_address, p_a_size);
        valid  = ((mask != 0) && (p_a_param == 0) && (p_a_corrupt == 0));
        s.d_op = OPCODE_TL_ACCESS_ACK;
        if ((p_a_opcode == OPCODE_TL_GET)) begin
          s.d_op = OPCODE_TL_ACCESS_ACK_DATA;
        end
        if (((p_a_opcode == OPCODE_TL_GET) || (p_a_opcode == OPCODE_TL_PUT_FULL))) begin
          if ((p_a_mask != mask)) begin
            valid = 1'b0;
          end
        end else begin
          if ((p_a_opcode == OPCODE_TL_PUT_PARTIAL)) begin
            if ((iand(p_a_mask, (15 - mask)) != 0)) begin
              valid = 1'b0;
            end
          end else begin
            valid = 1'b0;
          end
        end
        res.err  = RESP_SLVERR;
        res.data = word(0);
        if (valid) begin
          if ((p_a_opcode == OPCODE_TL_GET)) begin
            access_ram(s, ram, p_a_address, 0, word(0), mask, res);
          end else begin
            access_ram(s, ram, p_a_address, 1, p_a_data, p_a_mask, res);
          end
        end

        // Save the response and mark failed GET data as corrupt.
        s.d_pending = 1;
        s.d_sz      = p_a_size;
        s.d_src     = p_a_source;
        s.d_value   = res.data;
        s.d_error   = 0;
        s.d_bad     = 0;
        if ((res.err != RESP_OKAY)) begin
          s.d_error = 1;
          if ((p_a_opcode == OPCODE_TL_GET)) begin
            s.d_bad = 1;
          end
        end
      end
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    a_ready    = (p_a_ready != 0);
    d_valid    = (p_d_valid != 0);
    d_opcode   = p_d_opcode[3-1:0];
    d_param    = p_d_param[2-1:0];
    d_size     = p_d_size[3-1:0];
    d_source   = p_d_source[SOURCE_WIDTH-1:0];
    d_sink     = (p_d_sink != 0);
    d_denied   = (p_d_denied != 0);
    d_data     = p_d_data;
    d_corrupt  = (p_d_corrupt != 0);
  end

  // Commit the next state on the clock edge and apply the interface reset.
  always_ff @(posedge clk or posedge rst) begin : p_update_state
    if (rst == 1'b1) current_state <= reset_state();
    else current_state <= next_state;
  end
endmodule
