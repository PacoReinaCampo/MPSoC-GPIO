////////////////////////////////////////////////////////////////////////////////
//                                            __ _      _     _               //
//                                           / _(_)    | |   | |              //
//                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |              //
//               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |              //
//              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |              //
//               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|              //
//                  | |                                                       //
//                  |_|                                                       //
//                                                                            //
//                                                                            //
//              Peripheral-GPIO for MPSoC                                     //
//              General Purpose Input Output for MPSoC                        //
//              AMBA4 AXI4 Bus Interface                                      //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2025 by the author(s)
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
//
////////////////////////////////////////////////////////////////////////////////
// Author(s):
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>

import peripheral_axi4_pkg::*;

// Control GPIO direction, data and interrupt generation over AXI4.
// State updates on rising aclk edges with asynchronous active-low reset on aresetn.
module peripheral_gpio_axi4 #(
  // Set the widths of the AXI4 interface fields.
  parameter ID_WIDTH   = 4,
  parameter ADDR_WIDTH = 32,
  parameter DATA_WIDTH = 32,
  parameter STRB_WIDTH = DATA_WIDTH / 8
) (
  // Global Signals
  input aclk,
  input aresetn,

  // Write Address Channel
  input      [  ID_WIDTH-1:0] awid,
  input      [ADDR_WIDTH-1:0] awaddr,
  input      [           7:0] awlen,
  input      [           2:0] awsize,
  input      [           1:0] awburst,
  input                       awlock,
  input      [           3:0] awcache,
  input      [           2:0] awprot,
  input      [           3:0] awqos,
  input      [           3:0] awregion,
  input                       awvalid,
  output reg                  awready,

  // Write Data Channel
  input      [DATA_WIDTH-1:0] wdata,
  input      [STRB_WIDTH-1:0] wstrb,
  input                       wlast,
  input                       wvalid,
  output reg                  wready,

  // Write Response Channel
  output reg [ID_WIDTH-1:0] bid,
  output reg [         1:0] bresp,
  output reg                bvalid,
  input                     bready,

  // Read Address Channel
  input      [  ID_WIDTH-1:0] arid,
  input      [ADDR_WIDTH-1:0] araddr,
  input      [           7:0] arlen,
  input      [           2:0] arsize,
  input      [           1:0] arburst,
  input                       arlock,
  input      [           3:0] arcache,
  input      [           2:0] arprot,
  input      [           3:0] arqos,
  input      [           3:0] arregion,
  input                       arvalid,
  output reg                  arready,

  // Read Data Channel
  output reg [  ID_WIDTH-1:0] rid,
  output reg [DATA_WIDTH-1:0] rdata,
  output reg [           1:0] rresp,
  output reg                  rlast,
  output reg                  rvalid,
  input                       rready,

  // Interrupt from the enabled status bits.
  output reg irq_o,

  // External GPIO Interface
  input      [DATA_WIDTH-1:0] gpio_i,
  output reg [DATA_WIDTH-1:0] gpio_o,
  output reg [DATA_WIDTH-1:0] gpio_oe
);

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  // Word indices for the GPIO registers, with byte offsets shown alongside.
  localparam [3:0] REG_MODE = 4'd0;  // 0x00 Output mode
  localparam [3:0] REG_DIRECTION = 4'd1;  // 0x04 Pin direction
  localparam [3:0] REG_OUTPUT = 4'd2;  // 0x08 Output latch
  localparam [3:0] REG_INPUT = 4'd3;  // 0x0C Sampled level
  localparam [3:0] REG_TR_TYPE = 4'd4;  // 0x10 Trigger type
  localparam [3:0] REG_TR_LVL0 = 4'd5;  // 0x14 Low or falling trigger
  localparam [3:0] REG_TR_LVL1 = 4'd6;  // 0x18 High or rising trigger
  localparam [3:0] REG_TR_STAT = 4'd7;  // 0x1C Pending events
  localparam [3:0] REG_IRQ_ENA = 4'd8;  // 0x20 Interrupt enable

  // Input synchronization depth in clock cycles.
  localparam INPUT_STAGES = 2;

  // Phases of the independent AXI write channel.
  localparam [1:0] STATE_WRITE_IDLE = 2'd0;
  localparam [1:0] STATE_WRITE_DATA = 2'd1;
  localparam [1:0] STATE_WRITE_RESP = 2'd2;

  // Phases of the independent AXI read channel.
  localparam [1:0] STATE_READ_IDLE = 2'd0;
  localparam [1:0] STATE_READ_DATA = 2'd1;

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // Write FSM state
  reg [           1:0] w_state;
  reg [  ID_WIDTH-1:0] w_id_q;
  reg [ADDR_WIDTH-1:0] w_addr_q;
  reg [           7:0] w_rem_q;
  reg [           2:0] w_size_q;
  reg [           7:0] w_len_q;
  reg [           1:0] w_burst_q;
  reg [           1:0] w_resp_q;

  // Read FSM state
  reg [           1:0] r_state;
  reg [  ID_WIDTH-1:0] r_id_q;
  reg [ADDR_WIDTH-1:0] r_addr_q;
  reg [           7:0] r_rem_q;
  reg [           2:0] r_size_q;
  reg [           7:0] r_len_q;
  reg [           1:0] r_burst_q;

  // Control registers
  reg [DATA_WIDTH-1:0] mode_reg;
  reg [DATA_WIDTH-1:0] dir_reg;
  reg [DATA_WIDTH-1:0] out_reg;
  reg [DATA_WIDTH-1:0] in_reg;
  reg [DATA_WIDTH-1:0] tr_type_reg;
  reg [DATA_WIDTH-1:0] tr_lvl0_reg;
  reg [DATA_WIDTH-1:0] tr_lvl1_reg;
  reg [DATA_WIDTH-1:0] tr_stat_reg;
  reg [DATA_WIDTH-1:0] irq_ena_reg;

  // Trigger registers
  reg [DATA_WIDTH-1:0] tr_in_dly_reg;
  reg [DATA_WIDTH-1:0] tr_rising_edge_reg;
  reg [DATA_WIDTH-1:0] tr_falling_edge_reg;
  reg [DATA_WIDTH-1:0] tr_status;

  // Input synchroniser stages
  reg [DATA_WIDTH-1:0] input_regs[0:INPUT_STAGES-1];

  // Shared index for the input pipeline and per-pin loops.
  integer loop_index;

  //////////////////////////////////////////////////////////////////////////////
  // Functions
  //////////////////////////////////////////////////////////////////////////////

  // INCR aligns the next beat. WRAP keeps the upper address bits unchanged.
  function automatic [ADDR_WIDTH-1:0] next_addr;
    // Current address, beat size, burst length and type.
    input [ADDR_WIDTH-1:0] addr_i;
    input [2:0] size_i;
    input [7:0] len_i;
    input [1:0] burst_i;
    // Byte stride, wrap mask and candidate incremented address.
    reg [ADDR_WIDTH-1:0] step;
    reg [ADDR_WIDTH-1:0] mask;
    reg [ADDR_WIDTH-1:0] incr;
    begin
      step = 1 << size_i;
      mask = len_i << size_i;
      incr = (addr_i | (step - 1'b1)) + 1'b1;
      case (burst_i)
        AXI_BURST_TYPE_INCR: next_addr = incr;
        AXI_BURST_TYPE_WRAP: next_addr = (addr_i & ~mask) | (incr & mask);
        default:             next_addr = addr_i;
      endcase
    end
  endfunction

  // Reject offsets outside the implemented register window.
  function automatic is_oob;
    // Byte address presented by the bus master.
    input [ADDR_WIDTH-1:0] addr_i;
    begin
      is_oob = (addr_i[ADDR_WIDTH-1:6] != {ADDR_WIDTH - 6{1'b0}}) || (addr_i[5:2] > REG_IRQ_ENA);
    end
  endfunction

  // Replace only the bytes selected by the write strobes.
  function automatic [DATA_WIDTH-1:0] apply_strb;
    // Old word, incoming data and write strobes.
    input [DATA_WIDTH-1:0] orig_val;
    input [DATA_WIDTH-1:0] new_val;
    input [STRB_WIDTH-1:0] strb_i;
    // Byte lane selected by the write mask.
    integer idx;
    begin
      for (idx = 0; idx < STRB_WIDTH; idx = idx + 1) begin
        apply_strb[idx*8+:8] = strb_i[idx] ? new_val[idx*8+:8] : orig_val[idx*8+:8];
      end
    end
  endfunction

  // Clear written ones only in selected byte lanes.
  function automatic [DATA_WIDTH-1:0] apply_w1c;
    // Current status, clear bits and byte enables.
    input [DATA_WIDTH-1:0] orig_val;
    input [DATA_WIDTH-1:0] new_val;
    input [STRB_WIDTH-1:0] strb_i;
    // Byte lane selected by the write mask.
    integer idx;
    begin
      for (idx = 0; idx < STRB_WIDTH; idx = idx + 1) begin
        apply_w1c[idx*8+:8] = strb_i[idx] ? (orig_val[idx*8+:8] & ~new_val[idx*8+:8]) : orig_val[idx*8+:8];
      end
    end
  endfunction

  // Select read data by register offset.
  function automatic [DATA_WIDTH-1:0] read_reg_mux;
    // Word index of the selected GPIO register.
    input [3:0] idx_i;
    input [DATA_WIDTH-1:0] m_reg;
    input [DATA_WIDTH-1:0] d_reg;
    input [DATA_WIDTH-1:0] o_reg;
    input [DATA_WIDTH-1:0] i_reg;
    input [DATA_WIDTH-1:0] tt_reg;
    input [DATA_WIDTH-1:0] tl0_reg;
    input [DATA_WIDTH-1:0] tl1_reg;
    input [DATA_WIDTH-1:0] ts_reg;
    input [DATA_WIDTH-1:0] ie_reg;
    begin
      case (idx_i)
        REG_MODE:      read_reg_mux = m_reg;
        REG_DIRECTION: read_reg_mux = d_reg;
        REG_OUTPUT:    read_reg_mux = o_reg;
        REG_INPUT:     read_reg_mux = i_reg;
        REG_TR_TYPE:   read_reg_mux = tt_reg;
        REG_TR_LVL0:   read_reg_mux = tl0_reg;
        REG_TR_LVL1:   read_reg_mux = tl1_reg;
        REG_TR_STAT:   read_reg_mux = ts_reg;
        REG_IRQ_ENA:   read_reg_mux = ie_reg;
        default:       read_reg_mux = {DATA_WIDTH{1'b0}};
      endcase
    end
  endfunction

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  // AXI4 Write Channel FSM & Register Writes
  always @(posedge aclk or negedge aresetn) begin : p_write_channel
    if (!aresetn) begin
      w_state   <= STATE_WRITE_IDLE;
      awready   <= 1'b1;
      wready    <= 1'b0;
      bvalid    <= 1'b0;
      bid       <= {ID_WIDTH{1'b0}};
      bresp     <= AXI_RESPONSE_OKAY;
      w_id_q    <= {ID_WIDTH{1'b0}};
      w_addr_q  <= {ADDR_WIDTH{1'b0}};
      w_rem_q   <= 8'd0;
      w_size_q  <= 3'd0;
      w_len_q   <= 8'd0;
      w_burst_q <= AXI_BURST_TYPE_INCR;
      w_resp_q  <= AXI_RESPONSE_OKAY;

      mode_reg    <= {DATA_WIDTH{1'b0}};
      dir_reg     <= {DATA_WIDTH{1'b0}};
      out_reg     <= {DATA_WIDTH{1'b0}};
      tr_type_reg <= {DATA_WIDTH{1'b0}};
      tr_lvl0_reg <= {DATA_WIDTH{1'b0}};
      tr_lvl1_reg <= {DATA_WIDTH{1'b0}};
      tr_stat_reg <= {DATA_WIDTH{1'b0}};
      irq_ena_reg <= {DATA_WIDTH{1'b0}};
    end else begin
      tr_stat_reg <= tr_stat_reg | tr_status;

      case (w_state)
        STATE_WRITE_IDLE: begin
          awready <= 1'b1;
          wready  <= 1'b0;
          bvalid  <= 1'b0;
          if (awvalid && awready) begin
            awready   <= 1'b0;
            wready    <= 1'b1;
            w_id_q    <= awid;
            w_addr_q  <= awaddr;
            w_rem_q   <= awlen;
            w_size_q  <= awsize;
            w_len_q   <= awlen;
            w_burst_q <= awburst;
            w_resp_q  <= AXI_RESPONSE_OKAY;
            w_state   <= STATE_WRITE_DATA;
          end
        end

        STATE_WRITE_DATA: begin
          if (wvalid && wready) begin
            if (is_oob(w_addr_q)) begin
              w_resp_q <= AXI_RESPONSE_SLAVE_ERROR;
            end else begin
              case (w_addr_q[5:2])
                REG_MODE:              mode_reg <= apply_strb(mode_reg, wdata, wstrb);
                REG_DIRECTION:         dir_reg <= apply_strb(dir_reg, wdata, wstrb);
                REG_OUTPUT, REG_INPUT: out_reg <= apply_strb(out_reg, wdata, wstrb);
                REG_TR_TYPE:           tr_type_reg <= apply_strb(tr_type_reg, wdata, wstrb);
                REG_TR_LVL0:           tr_lvl0_reg <= apply_strb(tr_lvl0_reg, wdata, wstrb);
                REG_TR_LVL1:           tr_lvl1_reg <= apply_strb(tr_lvl1_reg, wdata, wstrb);
                REG_TR_STAT:           tr_stat_reg <= apply_w1c(tr_stat_reg, wdata, wstrb) | tr_status;
                REG_IRQ_ENA:           irq_ena_reg <= apply_strb(irq_ena_reg, wdata, wstrb);
                default:               ;
              endcase
            end

            if (wlast || (w_rem_q == 8'd0)) begin
              wready  <= 1'b0;
              bvalid  <= 1'b1;
              bid     <= w_id_q;
              bresp   <= is_oob(w_addr_q) ? AXI_RESPONSE_SLAVE_ERROR : w_resp_q;
              w_state <= STATE_WRITE_RESP;
            end else begin
              w_rem_q  <= w_rem_q - 8'd1;
              w_addr_q <= next_addr(w_addr_q, w_size_q, w_len_q, w_burst_q);
            end
          end
        end

        STATE_WRITE_RESP: begin
          if (bvalid && bready) begin
            bvalid  <= 1'b0;
            awready <= 1'b1;
            w_state <= STATE_WRITE_IDLE;
          end
        end

        default: begin
          w_state <= STATE_WRITE_IDLE;
          awready <= 1'b1;
          wready  <= 1'b0;
          bvalid  <= 1'b0;
        end
      endcase
    end
  end

  // AXI4 Read Channel FSM
  always @(posedge aclk or negedge aresetn) begin : p_read_channel
    if (!aresetn) begin
      r_state   <= STATE_READ_IDLE;
      arready   <= 1'b1;
      rvalid    <= 1'b0;
      rid       <= {ID_WIDTH{1'b0}};
      rdata     <= {DATA_WIDTH{1'b0}};
      rresp     <= AXI_RESPONSE_OKAY;
      rlast     <= 1'b0;
      r_id_q    <= {ID_WIDTH{1'b0}};
      r_addr_q  <= {ADDR_WIDTH{1'b0}};
      r_rem_q   <= 8'd0;
      r_size_q  <= 3'd0;
      r_len_q   <= 8'd0;
      r_burst_q <= AXI_BURST_TYPE_INCR;
    end else begin
      case (r_state)
        STATE_READ_IDLE: begin
          arready <= 1'b1;
          rvalid  <= 1'b0;
          rlast   <= 1'b0;
          if (arvalid && arready) begin
            arready   <= 1'b0;
            rvalid    <= 1'b1;
            rid       <= arid;
            r_id_q    <= arid;
            r_addr_q  <= next_addr(araddr, arsize, arlen, arburst);
            r_rem_q   <= arlen;
            r_size_q  <= arsize;
            r_len_q   <= arlen;
            r_burst_q <= arburst;
            rlast     <= (arlen == 8'd0);
            if (is_oob(araddr)) begin
              rdata <= {DATA_WIDTH{1'b0}};
              rresp <= AXI_RESPONSE_SLAVE_ERROR;
            end else begin
              rdata <= read_reg_mux(
                araddr[5:2],
                mode_reg,
                dir_reg,
                out_reg,
                in_reg,
                tr_type_reg,
                tr_lvl0_reg,
                tr_lvl1_reg,
                tr_stat_reg,
                irq_ena_reg
              );
              rresp <= AXI_RESPONSE_OKAY;
            end
            r_state <= STATE_READ_DATA;
          end
        end

        STATE_READ_DATA: begin
          if (rvalid && rready) begin
            if (rlast || (r_rem_q == 8'd0)) begin
              rvalid  <= 1'b0;
              rlast   <= 1'b0;
              arready <= 1'b1;
              r_state <= STATE_READ_IDLE;
            end else begin
              r_rem_q <= r_rem_q - 8'd1;
              rlast   <= (r_rem_q == 8'd1);
              rid     <= r_id_q;
              if (is_oob(r_addr_q)) begin
                rdata <= {DATA_WIDTH{1'b0}};
                rresp <= AXI_RESPONSE_SLAVE_ERROR;
              end else begin
                rdata <= read_reg_mux(
                  r_addr_q[5:2],
                  mode_reg,
                  dir_reg,
                  out_reg,
                  in_reg,
                  tr_type_reg,
                  tr_lvl0_reg,
                  tr_lvl1_reg,
                  tr_stat_reg,
                  irq_ena_reg
                );
                rresp <= AXI_RESPONSE_OKAY;
              end
              r_addr_q <= next_addr(r_addr_q, r_size_q, r_len_q, r_burst_q);
            end
          end
        end

        default: begin
          r_state <= STATE_READ_IDLE;
          arready <= 1'b1;
          rvalid  <= 1'b0;
          rlast   <= 1'b0;
        end
      endcase
    end
  end

  // Input synchroniser stages
  always @(posedge aclk or negedge aresetn) begin : p_synchronize_inputs
    if (!aresetn) begin
      for (loop_index = 0; loop_index < INPUT_STAGES; loop_index = loop_index + 1) begin
        input_regs[loop_index] <= {DATA_WIDTH{1'b0}};
      end
      in_reg <= {DATA_WIDTH{1'b0}};
    end else begin
      for (loop_index = 0; loop_index < INPUT_STAGES; loop_index = loop_index + 1) begin
        if (loop_index == 0) begin
          input_regs[loop_index] <= gpio_i;
        end else begin
          input_regs[loop_index] <= input_regs[loop_index-1];
        end
      end
      in_reg <= input_regs[INPUT_STAGES-1];
    end
  end

  // Push-pull / open-drain outputs
  always @(posedge aclk or negedge aresetn) begin : p_drive_pads
    if (!aresetn) begin
      gpio_o  <= {DATA_WIDTH{1'b0}};
      gpio_oe <= {DATA_WIDTH{1'b0}};
    end else begin
      for (loop_index = 0; loop_index < DATA_WIDTH; loop_index = loop_index + 1) begin
        gpio_o[loop_index]  <= mode_reg[loop_index] ? 1'b0 : out_reg[loop_index];
        gpio_oe[loop_index] <= dir_reg[loop_index] & ~(mode_reg[loop_index] ? out_reg[loop_index] : 1'b0);
      end
    end
  end

  // Trigger edge detection
  always @(posedge aclk or negedge aresetn) begin : p_detect_edges
    if (!aresetn) begin
      tr_in_dly_reg       <= {DATA_WIDTH{1'b0}};
      tr_rising_edge_reg  <= {DATA_WIDTH{1'b0}};
      tr_falling_edge_reg <= {DATA_WIDTH{1'b0}};
    end else begin
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg & ~tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg & ~in_reg;
    end
  end

  // Select enabled edges or levels independently for each pin.
  always @(*) begin : p_select_triggers
    for (loop_index = 0; loop_index < DATA_WIDTH; loop_index = loop_index + 1) begin
      if (tr_type_reg[loop_index]) begin
        tr_status[loop_index] = (tr_lvl0_reg[loop_index] & tr_falling_edge_reg[loop_index]) |
          (tr_lvl1_reg[loop_index] & tr_rising_edge_reg[loop_index]);
      end else begin
        tr_status[loop_index] = (tr_lvl0_reg[loop_index] & ~in_reg[loop_index]) |
          (tr_lvl1_reg[loop_index] & in_reg[loop_index]);
      end
    end
  end

  // Interrupt output
  always @(posedge aclk or negedge aresetn) begin : p_interrupt_request
    if (!aresetn) begin
      irq_o <= 1'b0;
    end else begin
      irq_o <= |(irq_ena_reg & tr_stat_reg);
    end
  end

endmodule
