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

// Control GPIO direction, data and interrupt generation over AHB4.
// State updates on rising hclk edges with asynchronous active-low reset on hresetn.
module peripheral_gpio_ahb4 #(
  // Set the widths of the AHB4 interface fields.
  parameter HADDR_SIZE = 32,
  parameter HDATA_SIZE = 32   // must be a multiple of 8 (32 recommended)
) (
  // AHB-Lite Slave Interface
  input                         hresetn,
  input                         hclk,
  input                         hsel,
  input      [HADDR_SIZE  -1:0] haddr,
  input      [HDATA_SIZE  -1:0] hwdata,
  output reg [HDATA_SIZE  -1:0] hrdata,
  input                         hwrite,
  input      [             2:0] hsize,
  input      [             2:0] hburst,
  input      [             3:0] hprot,
  input      [             1:0] htrans,
  input                         hmastlock,
  output reg                    hreadyout,
  input                         hready,
  output reg                    hresp,

  // Interrupt from the enabled status bits.
  output reg irq_o,

  // External GPIO Interface
  input      [HDATA_SIZE  -1:0] gpio_i,
  output reg [HDATA_SIZE  -1:0] gpio_o,
  output reg [HDATA_SIZE  -1:0] gpio_oe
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
  localparam STRB_SIZE = HDATA_SIZE / 8;

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // AHB4 pipeline state
  reg                  ahb_active_q;
  reg                  ahb_write_q;
  reg [HADDR_SIZE-1:0] ahb_addr_q;
  reg [           2:0] ahb_size_q;
  reg                  ahb_err_q;

  // Decode the requested register and validate the address.
  wire       addr_req;
  wire       addr_oob;
  wire [3:0] reg_idx_in;
  wire [3:0] reg_idx_q;

  // Control registers
  reg [HDATA_SIZE-1:0] mode_reg;
  reg [HDATA_SIZE-1:0] dir_reg;
  reg [HDATA_SIZE-1:0] out_reg;
  reg [HDATA_SIZE-1:0] in_reg;
  reg [HDATA_SIZE-1:0] tr_type_reg;
  reg [HDATA_SIZE-1:0] tr_lvl0_reg;
  reg [HDATA_SIZE-1:0] tr_lvl1_reg;
  reg [HDATA_SIZE-1:0] tr_stat_reg;
  reg [HDATA_SIZE-1:0] irq_ena_reg;

  // Trigger registers
  reg [HDATA_SIZE-1:0] tr_in_dly_reg;
  reg [HDATA_SIZE-1:0] tr_rising_edge_reg;
  reg [HDATA_SIZE-1:0] tr_falling_edge_reg;
  reg [HDATA_SIZE-1:0] tr_status;

  // Input synchroniser stages
  reg [HDATA_SIZE-1:0] input_regs[0:INPUT_STAGES-1];

  // Shared index for the input pipeline and per-pin loops.
  integer loop_index;

  //////////////////////////////////////////////////////////////////////////////
  // Functions
  //////////////////////////////////////////////////////////////////////////////

  // Select byte lanes from the transfer size and address.
  function automatic [STRB_SIZE-1:0] calc_be;
    // Transfer size and starting byte address.
    input [2:0] size_i;
    input [HADDR_SIZE-1:0] addr_i;
    // Unshifted lane enables for the transfer size.
    reg [STRB_SIZE -1:0] base_be;
    begin
      case (size_i)
        HSIZE_BYTE:  base_be = {{STRB_SIZE - 1{1'b0}}, 1'b1};
        HSIZE_HWORD: base_be = {{STRB_SIZE - 2{1'b0}}, 2'b11};
        default:     base_be = {STRB_SIZE{1'b1}};
      endcase
      if (STRB_SIZE >= 4) begin
        calc_be = base_be << addr_i[1:0];
      end else begin
        // Unshifted lane enables for the transfer size.
        calc_be = base_be;
      end
    end
  endfunction

  // Merge the enabled bytes into the previous register value.
  function automatic [HDATA_SIZE-1:0] apply_be;
    // Previous word, replacement data and byte enables.
    input [HDATA_SIZE-1:0] orig_val;
    input [HDATA_SIZE-1:0] new_val;
    input [STRB_SIZE -1:0] be_i;
    // Byte lane selected by the write mask.
    integer idx;
    begin
      for (idx = 0; idx < STRB_SIZE; idx = idx + 1) begin
        apply_be[idx*8+:8] = be_i[idx] ? new_val[idx*8+:8] : orig_val[idx*8+:8];
      end
    end
  endfunction

  // Clear written ones only in selected byte lanes.
  function automatic [HDATA_SIZE-1:0] apply_w1c;
    // Current status, clear bits and byte enables.
    input [HDATA_SIZE-1:0] orig_val;
    input [HDATA_SIZE-1:0] new_val;
    input [STRB_SIZE -1:0] be_i;
    // Byte lane selected by the write mask.
    integer idx;
    begin
      for (idx = 0; idx < STRB_SIZE; idx = idx + 1) begin
        apply_w1c[idx*8+:8] = be_i[idx] ? (orig_val[idx*8+:8] & ~new_val[idx*8+:8]) : orig_val[idx*8+:8];
      end
    end
  endfunction

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  assign addr_req   = hsel && hready && (htrans == HTRANS_NONSEQ || htrans == HTRANS_SEQ);
  assign reg_idx_in = haddr[5:2];
  assign reg_idx_q  = ahb_addr_q[5:2];
  assign addr_oob   = (haddr[HADDR_SIZE-1:6] != {HADDR_SIZE - 6{1'b0}}) || (haddr[5:2] > REG_IRQ_ENA);

  // AHB4-Lite Slave FSM & Register File
  always @(posedge hclk or negedge hresetn) begin : p_bus_pipeline
    if (!hresetn) begin
      ahb_active_q <= 1'b0;
      ahb_write_q  <= 1'b0;
      ahb_addr_q   <= {HADDR_SIZE{1'b0}};
      ahb_size_q   <= HSIZE_WORD;
      ahb_err_q    <= 1'b0;
      hreadyout    <= 1'b1;
      hresp        <= HRESP_OKAY;
      hrdata       <= {HDATA_SIZE{1'b0}};

      mode_reg    <= {HDATA_SIZE{1'b0}};
      dir_reg     <= {HDATA_SIZE{1'b0}};
      out_reg     <= {HDATA_SIZE{1'b0}};
      tr_type_reg <= {HDATA_SIZE{1'b0}};
      tr_lvl0_reg <= {HDATA_SIZE{1'b0}};
      tr_lvl1_reg <= {HDATA_SIZE{1'b0}};
      tr_stat_reg <= {HDATA_SIZE{1'b0}};
      irq_ena_reg <= {HDATA_SIZE{1'b0}};
    end else begin
      // Default trigger status accumulation
      tr_stat_reg <= tr_stat_reg | tr_status;

      if (ahb_err_q) begin
        // Second cycle of two-cycle AHB-Lite ERROR response
        ahb_err_q    <= 1'b0;
        hreadyout    <= 1'b1;
        hresp        <= HRESP_ERROR;
        ahb_active_q <= 1'b0;
      end else begin
        // Complete previous data phase if it was a valid write
        if (ahb_active_q && ahb_write_q && hready) begin
          case (reg_idx_q)
            REG_MODE: mode_reg <= apply_be(mode_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
            REG_DIRECTION: dir_reg <= apply_be(dir_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
            REG_OUTPUT, REG_INPUT: out_reg <= apply_be(out_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
            REG_TR_TYPE: tr_type_reg <= apply_be(tr_type_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
            REG_TR_LVL0: tr_lvl0_reg <= apply_be(tr_lvl0_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
            REG_TR_LVL1: tr_lvl1_reg <= apply_be(tr_lvl1_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
            REG_TR_STAT: tr_stat_reg <= apply_w1c(tr_stat_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q)) | tr_status;
            REG_IRQ_ENA: irq_ena_reg <= apply_be(irq_ena_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
            default: ;
          endcase
        end

        // Capture next address phase
        if (addr_req) begin
          if (addr_oob) begin
            ahb_err_q    <= 1'b1;
            hreadyout    <= 1'b0;
            hresp        <= HRESP_ERROR;
            ahb_active_q <= 1'b0;
            hrdata       <= {HDATA_SIZE{1'b0}};
          end else begin
            hreadyout    <= 1'b1;
            hresp        <= HRESP_OKAY;
            ahb_active_q <= 1'b1;
            ahb_write_q  <= hwrite;
            ahb_addr_q   <= haddr;
            ahb_size_q   <= hsize;

            if (!hwrite) begin
              // Read mux with write-to-read same-register bypass
              if (ahb_active_q && ahb_write_q && hready && (reg_idx_q == reg_idx_in) && (reg_idx_in != REG_INPUT)) begin
                case (reg_idx_in)
                  REG_MODE:      hrdata <= apply_be(mode_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
                  REG_DIRECTION: hrdata <= apply_be(dir_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
                  REG_OUTPUT:    hrdata <= apply_be(out_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
                  REG_TR_TYPE:   hrdata <= apply_be(tr_type_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
                  REG_TR_LVL0:   hrdata <= apply_be(tr_lvl0_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
                  REG_TR_LVL1:   hrdata <= apply_be(tr_lvl1_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
                  REG_TR_STAT:   hrdata <= apply_w1c(tr_stat_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q)) | tr_status;
                  REG_IRQ_ENA:   hrdata <= apply_be(irq_ena_reg, hwdata, calc_be(ahb_size_q, ahb_addr_q));
                  default:       hrdata <= {HDATA_SIZE{1'b0}};
                endcase
              end else begin
                case (reg_idx_in)
                  REG_MODE:      hrdata <= mode_reg;
                  REG_DIRECTION: hrdata <= dir_reg;
                  REG_OUTPUT:    hrdata <= out_reg;
                  REG_INPUT:     hrdata <= in_reg;
                  REG_TR_TYPE:   hrdata <= tr_type_reg;
                  REG_TR_LVL0:   hrdata <= tr_lvl0_reg;
                  REG_TR_LVL1:   hrdata <= tr_lvl1_reg;
                  REG_TR_STAT:   hrdata <= tr_stat_reg;
                  REG_IRQ_ENA:   hrdata <= irq_ena_reg;
                  default:       hrdata <= {HDATA_SIZE{1'b0}};
                endcase
              end
            end
          end
        end else if (hready) begin
          ahb_active_q <= 1'b0;
          hreadyout    <= 1'b1;
          hresp        <= HRESP_OKAY;
        end
      end
    end
  end

  // Input synchroniser stages
  always @(posedge hclk or negedge hresetn) begin : p_synchronize_inputs
    if (!hresetn) begin
      for (loop_index = 0; loop_index < INPUT_STAGES; loop_index = loop_index + 1) begin
        input_regs[loop_index] <= {HDATA_SIZE{1'b0}};
      end
      in_reg <= {HDATA_SIZE{1'b0}};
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

  // Push-pull / open-drain output and output-enable registers
  always @(posedge hclk or negedge hresetn) begin : p_drive_pads
    if (!hresetn) begin
      gpio_o  <= {HDATA_SIZE{1'b0}};
      gpio_oe <= {HDATA_SIZE{1'b0}};
    end else begin
      for (loop_index = 0; loop_index < HDATA_SIZE; loop_index = loop_index + 1) begin
        gpio_o[loop_index]  <= mode_reg[loop_index] ? 1'b0 : out_reg[loop_index];
        gpio_oe[loop_index] <= dir_reg[loop_index] & ~(mode_reg[loop_index] ? out_reg[loop_index] : 1'b0);
      end
    end
  end

  // Trigger edge detection
  always @(posedge hclk or negedge hresetn) begin : p_detect_edges
    if (!hresetn) begin
      tr_in_dly_reg       <= {HDATA_SIZE{1'b0}};
      tr_rising_edge_reg  <= {HDATA_SIZE{1'b0}};
      tr_falling_edge_reg <= {HDATA_SIZE{1'b0}};
    end else begin
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg & ~tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg & ~in_reg;
    end
  end

  // Select enabled edges or levels independently for each pin.
  always @(*) begin : p_select_triggers
    for (loop_index = 0; loop_index < HDATA_SIZE; loop_index = loop_index + 1) begin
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
  always @(posedge hclk or negedge hresetn) begin : p_interrupt_request
    if (!hresetn) begin
      irq_o <= 1'b0;
    end else begin
      irq_o <= |(irq_ena_reg & tr_stat_reg);
    end
  end

endmodule
