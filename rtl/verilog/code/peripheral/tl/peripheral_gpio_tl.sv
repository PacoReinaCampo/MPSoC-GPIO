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
//              TileLink TL-UL Bus Interface                                  //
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

import peripheral_tl_pkg::*;

// Control GPIO direction, data and interrupt generation over TileLink.
// State updates on rising clk edges with asynchronous active-low reset on rst_n.
module peripheral_gpio_tl #(
  // Set the widths of the TileLink interface fields.
  parameter ADDR_WIDTH   = TL_ADDR_WIDTH,
  parameter DATA_WIDTH   = TL_DATA_WIDTH,
  parameter MASK_WIDTH   = DATA_WIDTH / 8,
  parameter SIZE_WIDTH   = TL_SIZE_WIDTH,
  parameter SOURCE_WIDTH = TL_SOURCE_WIDTH
) (
  // Global Signals
  input clk,
  input rst_n,

  // Channel A (Master -> Slave)
  input                     a_valid,
  output                    a_ready,
  input  [             2:0] a_opcode,
  input  [             2:0] a_param,
  input  [  SIZE_WIDTH-1:0] a_size,
  input  [SOURCE_WIDTH-1:0] a_source,
  input  [  ADDR_WIDTH-1:0] a_address,
  input  [  MASK_WIDTH-1:0] a_mask,
  input  [  DATA_WIDTH-1:0] a_data,
  input                     a_corrupt,

  // Channel D (Slave -> Master)
  output reg                    d_valid,
  input                         d_ready,
  output reg [             2:0] d_opcode,
  output reg [             1:0] d_param,
  output reg [  SIZE_WIDTH-1:0] d_size,
  output reg [SOURCE_WIDTH-1:0] d_source,
  output reg                    d_sink,
  output reg                    d_denied,
  output reg [  DATA_WIDTH-1:0] d_data,
  output reg                    d_corrupt,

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

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // Decode the requested register and validate the address.
  wire [3:0] reg_idx;
  wire       addr_oob;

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

  // Merge the masked bytes into the previous register value.
  function automatic [DATA_WIDTH-1:0] apply_mask;
    // Previous word, replacement data and lane mask.
    input [DATA_WIDTH-1:0] orig_val;
    input [DATA_WIDTH-1:0] new_val;
    input [MASK_WIDTH-1:0] mask_i;
    // Byte lane selected by the write mask.
    integer idx;
    begin
      for (idx = 0; idx < MASK_WIDTH; idx = idx + 1) begin
        apply_mask[idx*8+:8] = mask_i[idx] ? new_val[idx*8+:8] : orig_val[idx*8+:8];
      end
    end
  endfunction

  // Clear written ones only in selected byte lanes.
  function automatic [DATA_WIDTH-1:0] apply_w1c;
    // Current status, clear bits and byte enables.
    input [DATA_WIDTH-1:0] orig_val;
    input [DATA_WIDTH-1:0] new_val;
    input [MASK_WIDTH-1:0] mask_i;
    // Byte lane selected by the write mask.
    integer idx;
    begin
      for (idx = 0; idx < MASK_WIDTH; idx = idx + 1) begin
        apply_w1c[idx*8+:8] = mask_i[idx] ? (orig_val[idx*8+:8] & ~new_val[idx*8+:8]) : orig_val[idx*8+:8];
      end
    end
  endfunction

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  assign reg_idx  = a_address[5:2];
  assign addr_oob = (a_address[ADDR_WIDTH-1:6] != {ADDR_WIDTH - 6{1'b0}}) || (a_address[5:2] > REG_IRQ_ENA);
  assign a_ready  = !d_valid;

  // TileLink TL-UL Channel A/D Handler & Register File
  always @(posedge clk or negedge rst_n) begin : p_service_request
    if (!rst_n) begin
      d_valid   <= 1'b0;
      d_opcode  <= OPCODE_TL_D_ACCESS_ACK;
      d_param   <= 2'b00;
      d_size    <= {SIZE_WIDTH{1'b0}};
      d_source  <= {SOURCE_WIDTH{1'b0}};
      d_sink    <= 1'b0;
      d_denied  <= 1'b0;
      d_data    <= {DATA_WIDTH{1'b0}};
      d_corrupt <= 1'b0;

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

      if (d_valid && d_ready) begin
        d_valid <= 1'b0;
      end

      if (a_valid && a_ready) begin
        d_valid  <= 1'b1;
        d_param  <= 2'b00;
        d_size   <= a_size;
        d_source <= a_source;
        d_sink   <= 1'b0;

        case (a_opcode)
          OPCODE_TL_A_PUT_FULL_DATA, OPCODE_TL_A_PUT_PARTIAL_DATA: begin
            d_opcode  <= OPCODE_TL_D_ACCESS_ACK;
            d_data    <= {DATA_WIDTH{1'b0}};
            d_corrupt <= 1'b0;
            if (addr_oob || a_corrupt) begin
              d_denied <= 1'b1;
            end else begin
              d_denied <= 1'b0;
              case (reg_idx)
                REG_MODE:              mode_reg <= apply_mask(mode_reg, a_data, a_mask);
                REG_DIRECTION:         dir_reg <= apply_mask(dir_reg, a_data, a_mask);
                REG_OUTPUT, REG_INPUT: out_reg <= apply_mask(out_reg, a_data, a_mask);
                REG_TR_TYPE:           tr_type_reg <= apply_mask(tr_type_reg, a_data, a_mask);
                REG_TR_LVL0:           tr_lvl0_reg <= apply_mask(tr_lvl0_reg, a_data, a_mask);
                REG_TR_LVL1:           tr_lvl1_reg <= apply_mask(tr_lvl1_reg, a_data, a_mask);
                REG_TR_STAT:           tr_stat_reg <= apply_w1c(tr_stat_reg, a_data, a_mask) | tr_status;
                REG_IRQ_ENA:           irq_ena_reg <= apply_mask(irq_ena_reg, a_data, a_mask);
                default:               ;
              endcase
            end
          end

          OPCODE_TL_A_GET: begin
            d_opcode <= OPCODE_TL_D_ACCESS_ACK_DATA;
            if (addr_oob || a_corrupt) begin
              d_denied  <= 1'b1;
              d_corrupt <= 1'b1;
              d_data    <= {DATA_WIDTH{1'b0}};
            end else begin
              d_denied  <= 1'b0;
              d_corrupt <= 1'b0;
              case (reg_idx)
                REG_MODE:      d_data <= mode_reg;
                REG_DIRECTION: d_data <= dir_reg;
                REG_OUTPUT:    d_data <= out_reg;
                REG_INPUT:     d_data <= in_reg;
                REG_TR_TYPE:   d_data <= tr_type_reg;
                REG_TR_LVL0:   d_data <= tr_lvl0_reg;
                REG_TR_LVL1:   d_data <= tr_lvl1_reg;
                REG_TR_STAT:   d_data <= tr_stat_reg;
                REG_IRQ_ENA:   d_data <= irq_ena_reg;
                default:       d_data <= {DATA_WIDTH{1'b0}};
              endcase
            end
          end

          default: begin
            d_opcode  <= OPCODE_TL_D_ACCESS_ACK;
            d_denied  <= 1'b1;
            d_corrupt <= 1'b0;
            d_data    <= {DATA_WIDTH{1'b0}};
          end
        endcase
      end
    end
  end

  // Input synchroniser stages
  always @(posedge clk or negedge rst_n) begin : p_synchronize_inputs
    if (!rst_n) begin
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
  always @(posedge clk or negedge rst_n) begin : p_drive_pads
    if (!rst_n) begin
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
  always @(posedge clk or negedge rst_n) begin : p_detect_edges
    if (!rst_n) begin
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
  always @(posedge clk or negedge rst_n) begin : p_interrupt_request
    if (!rst_n) begin
      irq_o <= 1'b0;
    end else begin
      irq_o <= |(irq_ena_reg & tr_stat_reg);
    end
  end

endmodule
