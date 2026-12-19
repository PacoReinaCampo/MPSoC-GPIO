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
//              AMBA4 AHB-Lite Bus Interface                                  //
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

import peripheral_ahb4_pkg::*;

module peripheral_gpio_ahb4 #(
  parameter HADDR_SIZE = 32,
  parameter HDATA_SIZE = 32   // must be a multiple of 8 (32 recommended)
) (
  // AHB-Lite Slave Interface
  input                         HRESETn,
  input                         HCLK,
  input                         HSEL,
  input      [HADDR_SIZE  -1:0] HADDR,
  input      [HDATA_SIZE  -1:0] HWDATA,
  output reg [HDATA_SIZE  -1:0] HRDATA,
  input                         HWRITE,
  input      [             2:0] HSIZE,
  input      [             2:0] HBURST,
  input      [             3:0] HPROT,
  input      [             1:0] HTRANS,
  input                         HMASTLOCK,
  output reg                    HREADYOUT,
  input                         HREADY,
  output reg                    HRESP,

  // Interrupt
  output reg                    irq_o,

  // External GPIO Interface
  input      [HDATA_SIZE  -1:0] gpio_i,
  output reg [HDATA_SIZE  -1:0] gpio_o,
  output reg [HDATA_SIZE  -1:0] gpio_oe
);

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  localparam [3:0] REG_MODE      = 4'd0;  // 0x00
  localparam [3:0] REG_DIRECTION = 4'd1;  // 0x04
  localparam [3:0] REG_OUTPUT    = 4'd2;  // 0x08
  localparam [3:0] REG_INPUT     = 4'd3;  // 0x0C
  localparam [3:0] REG_TR_TYPE   = 4'd4;  // 0x10
  localparam [3:0] REG_TR_LVL0   = 4'd5;  // 0x14
  localparam [3:0] REG_TR_LVL1   = 4'd6;  // 0x18
  localparam [3:0] REG_TR_STAT   = 4'd7;  // 0x1C
  localparam [3:0] REG_IRQ_ENA   = 4'd8;  // 0x20

  localparam INPUT_STAGES = 2;
  localparam STRB_SIZE    = HDATA_SIZE / 8;

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // AHB4 pipeline state
  reg                   ahb_active_q;
  reg                   ahb_write_q;
  reg  [HADDR_SIZE-1:0] ahb_addr_q;
  reg  [           2:0] ahb_size_q;
  reg                   ahb_err_q;

  wire                  addr_req;
  wire                  addr_oob;
  wire [           3:0] reg_idx_in;
  wire [           3:0] reg_idx_q;

  // Control registers
  reg  [HDATA_SIZE-1:0] mode_reg;
  reg  [HDATA_SIZE-1:0] dir_reg;
  reg  [HDATA_SIZE-1:0] out_reg;
  reg  [HDATA_SIZE-1:0] in_reg;
  reg  [HDATA_SIZE-1:0] tr_type_reg;
  reg  [HDATA_SIZE-1:0] tr_lvl0_reg;
  reg  [HDATA_SIZE-1:0] tr_lvl1_reg;
  reg  [HDATA_SIZE-1:0] tr_stat_reg;
  reg  [HDATA_SIZE-1:0] irq_ena_reg;

  // Trigger registers
  reg  [HDATA_SIZE-1:0] tr_in_dly_reg;
  reg  [HDATA_SIZE-1:0] tr_rising_edge_reg;
  reg  [HDATA_SIZE-1:0] tr_falling_edge_reg;
  reg  [HDATA_SIZE-1:0] tr_status;

  // Input synchroniser stages
  reg  [HDATA_SIZE-1:0] input_regs [0:INPUT_STAGES-1];

  integer n;

  //////////////////////////////////////////////////////////////////////////////
  // Functions
  //////////////////////////////////////////////////////////////////////////////

  function automatic [STRB_SIZE-1:0] calc_be;
    input [           2:0] size_i;
    input [HADDR_SIZE-1:0] addr_i;
    reg   [STRB_SIZE -1:0] base_be;
    begin
      case (size_i)
        HSIZE_BYTE:  base_be = {{STRB_SIZE-1{1'b0}}, 1'b1};
        HSIZE_HWORD: base_be = {{STRB_SIZE-2{1'b0}}, 2'b11};
        default:     base_be = {STRB_SIZE{1'b1}};
      endcase
      if (STRB_SIZE >= 4) begin
        calc_be = base_be << addr_i[1:0];
      end else begin
        calc_be = base_be;
      end
    end
  endfunction

  function automatic [HDATA_SIZE-1:0] apply_be;
    input [HDATA_SIZE-1:0] orig_val;
    input [HDATA_SIZE-1:0] new_val;
    input [STRB_SIZE -1:0] be_i;
    integer idx;
    begin
      for (idx = 0; idx < STRB_SIZE; idx = idx + 1) begin
        apply_be[idx*8 +: 8] = be_i[idx] ? new_val[idx*8 +: 8] : orig_val[idx*8 +: 8];
      end
    end
  endfunction

  function automatic [HDATA_SIZE-1:0] apply_w1c;
    input [HDATA_SIZE-1:0] orig_val;
    input [HDATA_SIZE-1:0] new_val;
    input [STRB_SIZE -1:0] be_i;
    integer idx;
    begin
      for (idx = 0; idx < STRB_SIZE; idx = idx + 1) begin
        apply_w1c[idx*8 +: 8] = be_i[idx] ? (orig_val[idx*8 +: 8] & ~new_val[idx*8 +: 8]) : orig_val[idx*8 +: 8];
      end
    end
  endfunction

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  assign addr_req   = HSEL && HREADY && (HTRANS == HTRANS_NONSEQ || HTRANS == HTRANS_SEQ);
  assign reg_idx_in = HADDR[5:2];
  assign reg_idx_q  = ahb_addr_q[5:2];
  assign addr_oob   = (HADDR[HADDR_SIZE-1:6] != {HADDR_SIZE-6{1'b0}}) || (HADDR[5:2] > REG_IRQ_ENA);

  // AHB4-Lite Slave FSM & Register File
  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      ahb_active_q <= 1'b0;
      ahb_write_q  <= 1'b0;
      ahb_addr_q   <= {HADDR_SIZE{1'b0}};
      ahb_size_q   <= HSIZE_WORD;
      ahb_err_q    <= 1'b0;
      HREADYOUT    <= 1'b1;
      HRESP        <= HRESP_OKAY;
      HRDATA       <= {HDATA_SIZE{1'b0}};

      mode_reg     <= {HDATA_SIZE{1'b0}};
      dir_reg      <= {HDATA_SIZE{1'b0}};
      out_reg      <= {HDATA_SIZE{1'b0}};
      tr_type_reg  <= {HDATA_SIZE{1'b0}};
      tr_lvl0_reg  <= {HDATA_SIZE{1'b0}};
      tr_lvl1_reg  <= {HDATA_SIZE{1'b0}};
      tr_stat_reg  <= {HDATA_SIZE{1'b0}};
      irq_ena_reg  <= {HDATA_SIZE{1'b0}};
    end else begin
      // Default trigger status accumulation
      tr_stat_reg <= tr_stat_reg | tr_status;

      if (ahb_err_q) begin
        // Second cycle of two-cycle AHB-Lite ERROR response
        ahb_err_q    <= 1'b0;
        HREADYOUT    <= 1'b1;
        HRESP        <= HRESP_ERROR;
        ahb_active_q <= 1'b0;
      end else begin
        // Complete previous data phase if it was a valid write
        if (ahb_active_q && ahb_write_q && HREADY) begin
          case (reg_idx_q)
            REG_MODE:      mode_reg    <= apply_be(mode_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
            REG_DIRECTION: dir_reg     <= apply_be(dir_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
            REG_OUTPUT,
            REG_INPUT:     out_reg     <= apply_be(out_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
            REG_TR_TYPE:   tr_type_reg <= apply_be(tr_type_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
            REG_TR_LVL0:   tr_lvl0_reg <= apply_be(tr_lvl0_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
            REG_TR_LVL1:   tr_lvl1_reg <= apply_be(tr_lvl1_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
            REG_TR_STAT:   tr_stat_reg <= apply_w1c(tr_stat_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q)) | tr_status;
            REG_IRQ_ENA:   irq_ena_reg <= apply_be(irq_ena_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
            default: ;
          endcase
        end

        // Capture next address phase
        if (addr_req) begin
          if (addr_oob) begin
            ahb_err_q    <= 1'b1;
            HREADYOUT    <= 1'b0;
            HRESP        <= HRESP_ERROR;
            ahb_active_q <= 1'b0;
            HRDATA       <= {HDATA_SIZE{1'b0}};
          end else begin
            HREADYOUT    <= 1'b1;
            HRESP        <= HRESP_OKAY;
            ahb_active_q <= 1'b1;
            ahb_write_q  <= HWRITE;
            ahb_addr_q   <= HADDR;
            ahb_size_q   <= HSIZE;

            if (!HWRITE) begin
              // Read mux with write-to-read same-register bypass
              if (ahb_active_q && ahb_write_q && HREADY && (reg_idx_q == reg_idx_in) && (reg_idx_in != REG_INPUT)) begin
                case (reg_idx_in)
                  REG_MODE:      HRDATA <= apply_be(mode_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
                  REG_DIRECTION: HRDATA <= apply_be(dir_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
                  REG_OUTPUT:    HRDATA <= apply_be(out_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
                  REG_TR_TYPE:   HRDATA <= apply_be(tr_type_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
                  REG_TR_LVL0:   HRDATA <= apply_be(tr_lvl0_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
                  REG_TR_LVL1:   HRDATA <= apply_be(tr_lvl1_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
                  REG_TR_STAT:   HRDATA <= apply_w1c(tr_stat_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q)) | tr_status;
                  REG_IRQ_ENA:   HRDATA <= apply_be(irq_ena_reg, HWDATA, calc_be(ahb_size_q, ahb_addr_q));
                  default:       HRDATA <= {HDATA_SIZE{1'b0}};
                endcase
              end else begin
                case (reg_idx_in)
                  REG_MODE:      HRDATA <= mode_reg;
                  REG_DIRECTION: HRDATA <= dir_reg;
                  REG_OUTPUT:    HRDATA <= out_reg;
                  REG_INPUT:     HRDATA <= in_reg;
                  REG_TR_TYPE:   HRDATA <= tr_type_reg;
                  REG_TR_LVL0:   HRDATA <= tr_lvl0_reg;
                  REG_TR_LVL1:   HRDATA <= tr_lvl1_reg;
                  REG_TR_STAT:   HRDATA <= tr_stat_reg;
                  REG_IRQ_ENA:   HRDATA <= irq_ena_reg;
                  default:       HRDATA <= {HDATA_SIZE{1'b0}};
                endcase
              end
            end
          end
        end else if (HREADY) begin
          ahb_active_q <= 1'b0;
          HREADYOUT    <= 1'b1;
          HRESP        <= HRESP_OKAY;
        end
      end
    end
  end

  // Input synchroniser stages
  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      for (n = 0; n < INPUT_STAGES; n = n + 1) begin
        input_regs[n] <= {HDATA_SIZE{1'b0}};
      end
      in_reg <= {HDATA_SIZE{1'b0}};
    end else begin
      for (n = 0; n < INPUT_STAGES; n = n + 1) begin
        if (n == 0) begin
          input_regs[n] <= gpio_i;
        end else begin
          input_regs[n] <= input_regs[n-1];
        end
      end
      in_reg <= input_regs[INPUT_STAGES-1];
    end
  end

  // Push-pull / open-drain output and output-enable registers
  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      gpio_o  <= {HDATA_SIZE{1'b0}};
      gpio_oe <= {HDATA_SIZE{1'b0}};
    end else begin
      for (n = 0; n < HDATA_SIZE; n = n + 1) begin
        gpio_o[n]  <= mode_reg[n] ? 1'b0 : out_reg[n];
        gpio_oe[n] <= dir_reg[n] & ~(mode_reg[n] ? out_reg[n] : 1'b0);
      end
    end
  end

  // Trigger edge detection
  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      tr_in_dly_reg       <= {HDATA_SIZE{1'b0}};
      tr_rising_edge_reg  <= {HDATA_SIZE{1'b0}};
      tr_falling_edge_reg <= {HDATA_SIZE{1'b0}};
    end else begin
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg & ~tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg & ~in_reg;
    end
  end

  always @(*) begin
    for (n = 0; n < HDATA_SIZE; n = n + 1) begin
      if (tr_type_reg[n]) begin
        tr_status[n] = (tr_lvl0_reg[n] & tr_falling_edge_reg[n]) | (tr_lvl1_reg[n] & tr_rising_edge_reg[n]);
      end else begin
        tr_status[n] = (tr_lvl0_reg[n] & ~in_reg[n]) | (tr_lvl1_reg[n] & in_reg[n]);
      end
    end
  end

  // Interrupt output
  always @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      irq_o <= 1'b0;
    end else begin
      irq_o <= |(irq_ena_reg & tr_stat_reg);
    end
  end

endmodule
