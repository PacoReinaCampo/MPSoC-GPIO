// APB4 bus functional model with a ready/valid command interface.
// Submit one command at a time. REQ_ADDR is a byte address and REQ_SIZE is log2(bytes).
// Request and response data are right justified. The model selects the bus byte lanes.
// Hold REQ_VALID and its payload until REQ_READY. Hold the response until RESP_READY.
// Response codes: 0 = OK, 1 = invalid command or protocol response, 2 = target error,
// 3 = AXI decode error. The model waits for bus completion or an explicit reset.
// The bus pins can connect to the optional reference target included below.
// Each command runs on the supplied protocol clock.
module peripheral_dbg_apb4 (
  // Sample commands on the rising edge of pclk with synchronous active-low reset.
  input logic pclk,
  input logic presetn,

  // Host command and response channels.
  input  logic        req_valid,
  output logic        req_ready,
  input  logic        req_write,
  input  logic [31:0] req_addr,
  input  logic [ 1:0] req_size,
  input  logic [31:0] req_wdata,
  output logic        resp_valid,
  input  logic        resp_ready,
  output logic [ 1:0] resp_code,
  output logic [31:0] resp_rdata,

  // Bus master interface, connected to the selected target.
  output logic        psel,
  output logic        penable,
  output logic [31:0] paddr,
  output logic        pwrite,
  output logic [ 2:0] pprot,
  output logic [31:0] pwdata,
  output logic [ 3:0] pstrb,
  input  logic [31:0] prdata,
  input  logic        pready,
  input  logic        pslverr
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
    STATE_SETUP,
    STATE_ACCESS_PHASE
  } state_t;

  // Phase of the outstanding command.
  state_t          state;
  // Latched request fields and response values.
  logic   [32-1:0] address;
  logic   [ 2-1:0] size_code;
  logic   [32-1:0] payload;
  logic   [ 4-1:0] strobe;
  logic   [ 2-1:0] response_code;
  logic   [32-1:0] response_data;
  logic            write_request;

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

  // Derive bus outputs from the latched command and the current handshake phase.
  always_comb begin : p_drive_bus
    req_ready  = '0;
    resp_valid = '0;
    resp_code  = '0;
    resp_rdata = '0;
    psel       = '0;
    penable    = '0;
    paddr      = '0;
    pwrite     = '0;
    pprot      = '0;
    pwdata     = '0;
    pstrb      = '0;

    if ((presetn == 1'd1)) begin
      case (state)
        STATE_IDLE: begin
          req_ready = 1'd1;
        end
        STATE_RESPONSE: begin
          resp_valid = 1'd1;
          resp_code  = response_code;
          resp_rdata = response_data;
        end
        STATE_SETUP, STATE_ACCESS_PHASE: begin
          psel   = 1'd1;
          paddr  = {address[31:2], 2'b00};
          pwrite = write_request;
          pwdata = payload;
          if ((state == STATE_ACCESS_PHASE)) begin
            penable = 1'd1;
          end
          if ((write_request == 1'd1)) begin
            pstrb = strobe;
          end
        end
      endcase
    end
  end

  // Latch an accepted command once and retain its response until consumed.
  always_ff @(posedge pclk) begin : p_command_state
    if ((presetn == 1'd0)) begin
      state         <= STATE_IDLE;
      address       <= 32'd0;
      size_code     <= 2'd0;
      payload       <= 32'd0;
      strobe        <= 4'd0;
      response_code <= OKAY;
      response_data <= 32'd0;
      write_request <= 1'd0;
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
              state         <= STATE_SETUP;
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
        STATE_SETUP: begin
          state <= STATE_ACCESS_PHASE;
        end
        STATE_ACCESS_PHASE: begin
          if ((pready == 1'd1)) begin
            if ((pslverr == 1'd1)) begin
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
                response_data <= unpack_data(prdata, address, size_code);
                state         <= STATE_RESPONSE;
              end
            end
          end
        end
      endcase
    end
  end
endmodule

// Optional APB4 reference target for the BFM.
// The default window contains eight 32-bit registers. Reset clears their contents.
// The target decodes byte addresses within its configured window.
// Model a byte-enabled APB4 target backed by resettable word storage.
module peripheral_bfm_target_apb4 #(
  // Configure the register window and interface.
  parameter int          DEPTH_WORDS = 8,
  parameter logic [31:0] BASE_ADDR   = 32'h00000000
) (
  // Target clock and active-low reset.
  input logic pclk,
  input logic presetn,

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
  output logic        pslverr
);
  // Size of the decoded address window in bytes.
  localparam int WINDOW_SIZE = DEPTH_WORDS * 4;

  // Status encodings returned by the access task.
  localparam int RESP_OKAY = 0;
  localparam int RESP_SLVERR = 2;
  localparam int RESP_DECERR = 3;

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
  end

  // Commit only the selected lanes at the clock edge. Read data is captured
  // by the bus adapter where the protocol requires a buffered response.
  always_ff @(posedge pclk) begin : p_memory_write
    if (presetn == 1'b0) begin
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
    int      p_presetn;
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

    p_presetn    = int'(presetn);
    p_psel       = int'(psel);
    p_penable    = int'(penable);
    p_paddr      = paddr;
    p_pwrite     = int'(pwrite);
    p_pprot      = int'(pprot);
    p_pwdata     = pwdata;
    p_pstrb      = int'(pstrb);
    p_prdata     = word(0);
    p_pready     = 0;
    p_pslverr    = 0;
    s            = current_state;
    s.write_mask = 0;
    res.data     = word(0);
    res.err      = RESP_OKAY;
    if ((p_presetn == 0)) begin
      s = reset_state();
    end else begin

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
            access_ram(s, ram, s.address, s.wr, s.value, mask, res);  // Complete the APB access.
            p_prdata = res.data;
            if ((res.err != RESP_OKAY)) begin
              p_pslverr = 1;
            end
          end
          s.setup = 0;
        end
      end
    end

    // Publish the updated state and interface outputs.
    next_state = s;
    prdata     = p_prdata;
    pready     = (p_pready != 0);
    pslverr    = (p_pslverr != 0);
  end

  always_ff @(posedge pclk or negedge presetn) begin : p_update_state  // Asynchronous reset takes priority.
    if (presetn == 1'b0) current_state <= reset_state();
    else current_state <= next_state;
  end
endmodule
