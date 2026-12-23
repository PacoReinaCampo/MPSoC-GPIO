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
//              AMBA4 APB-Lite Bus Interface                                  //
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

// Control GPIO direction, data and interrupt generation over APB4.
// State updates on rising pclk edges with asynchronous active-low reset on presetn.
module peripheral_gpio_apb4 #(
  // Set the widths of the APB4 interface fields.
  parameter PDATA_SIZE = 8,  // must be a multiple of 8
  parameter PADDR_SIZE = 4
) (
  // APB4 clock, reset and bus signals.
  input                         presetn,
  input                         pclk,
  input                         psel,
  input                         penable,
  input      [PADDR_SIZE  -1:0] paddr,
  input                         pwrite,
  input      [PDATA_SIZE/8-1:0] pstrb,
  input      [PDATA_SIZE  -1:0] pwdata,
  output reg [PDATA_SIZE  -1:0] prdata,
  output                        pready,
  output                        pslverr,

  // Signal enabled pending interrupts.
  output reg irq_o,

  // Pad inputs, drive values and per-pin output enables.
  input      [PDATA_SIZE  -1:0] gpio_i,
  output reg [PDATA_SIZE  -1:0] gpio_o,
  output reg [PDATA_SIZE  -1:0] gpio_oe
);

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  // APB register indices for the GPIO and trigger controls.
  localparam [PADDR_SIZE-1:0] MODE = 0;
  localparam [PADDR_SIZE-1:0] DIRECTION = 1;
  localparam [PADDR_SIZE-1:0] OUTPUT = 2;
  localparam [PADDR_SIZE-1:0] INPUT = 3;
  localparam [PADDR_SIZE-1:0] TR_TYPE = 4;
  localparam [PADDR_SIZE-1:0] TR_LVL0 = 5;
  localparam [PADDR_SIZE-1:0] TR_LVL1 = 6;
  localparam [PADDR_SIZE-1:0] TR_STAT = 7;
  localparam [PADDR_SIZE-1:0] IRQ_ENA = 8;

  // Input synchronization depth in clock cycles.
  localparam INPUT_STAGES = 2;
  localparam STRB_SIZE = PDATA_SIZE / 8;

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // Control registers
  reg [PDATA_SIZE-1:0] mode_reg;
  reg [PDATA_SIZE-1:0] dir_reg;
  reg [PDATA_SIZE-1:0] out_reg;
  reg [PDATA_SIZE-1:0] in_reg;
  reg [PDATA_SIZE-1:0] tr_type_reg;
  reg [PDATA_SIZE-1:0] tr_lvl0_reg;
  reg [PDATA_SIZE-1:0] tr_lvl1_reg;
  reg [PDATA_SIZE-1:0] tr_stat_reg;
  reg [PDATA_SIZE-1:0] irq_ena_reg;

  // Trigger registers
  reg [PDATA_SIZE-1:0] tr_in_dly_reg;
  reg [PDATA_SIZE-1:0] tr_rising_edge_reg;
  reg [PDATA_SIZE-1:0] tr_falling_edge_reg;
  reg [PDATA_SIZE-1:0] tr_status;

  // Input synchroniser stages
  reg [PDATA_SIZE-1:0] input_regs[0:INPUT_STAGES-1];

  // Shared index for the input pipeline and per-pin loops.
  integer loop_index;

  //////////////////////////////////////////////////////////////////////////////
  // Functions
  //////////////////////////////////////////////////////////////////////////////

  // Is this a valid write access?
  function automatic is_write;
    // APB select, enable and write controls.
    input sel_i;
    input ena_i;
    input wr_i;
    begin
      is_write = sel_i & ena_i & wr_i;
    end
  endfunction

  // Is this a valid write to a specific address?
  function automatic is_write_to_adr;
    // APB transfer controls and current and target addresses.
    input sel_i;
    input ena_i;
    input wr_i;
    input [PADDR_SIZE-1:0] cur_addr;
    input [PADDR_SIZE-1:0] target_addr;
    begin
      is_write_to_adr = is_write(sel_i, ena_i, wr_i) & (cur_addr == target_addr);
    end
  endfunction

  // Apply byte strobes for normal register write
  function automatic [PDATA_SIZE-1:0] get_write_value;
    // Retained word, write data and byte strobes.
    input [PDATA_SIZE-1:0] orig_val;
    input [PDATA_SIZE-1:0] wdata_i;
    input [STRB_SIZE -1:0] strb_i;
    // Byte lane selected by the write mask.
    integer idx;
    begin
      for (idx = 0; idx < STRB_SIZE; idx = idx + 1) begin
        get_write_value[idx*8+:8] = strb_i[idx] ? wdata_i[idx*8+:8] : orig_val[idx*8+:8];
      end
    end
  endfunction

  // Apply byte strobes for write-1-to-clear register
  function automatic [PDATA_SIZE-1:0] get_clearonwrite_value;
    // Current status, clear bits and write strobes.
    input [PDATA_SIZE-1:0] orig_val;
    input [PDATA_SIZE-1:0] wdata_i;
    input [STRB_SIZE -1:0] strb_i;
    // Byte lane selected by the write mask.
    integer idx;
    begin
      for (idx = 0; idx < STRB_SIZE; idx = idx + 1) begin
        get_clearonwrite_value[idx*8+:8] = strb_i[idx] ? (orig_val[idx*8+:8] & ~wdata_i[idx*8+:8]) : orig_val[idx*8+:8];
      end
    end
  endfunction

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  // Zero-wait-state APB4 slave
  assign pready  = 1'b1;
  assign pslverr = 1'b0;

  // APB Writes
  always @(posedge pclk or negedge presetn) begin : p_write_registers
    if (!presetn) begin
      mode_reg    <= {PDATA_SIZE{1'b0}};
      dir_reg     <= {PDATA_SIZE{1'b0}};
      out_reg     <= {PDATA_SIZE{1'b0}};
      tr_type_reg <= {PDATA_SIZE{1'b0}};
      tr_lvl0_reg <= {PDATA_SIZE{1'b0}};
      tr_lvl1_reg <= {PDATA_SIZE{1'b0}};
      tr_stat_reg <= {PDATA_SIZE{1'b0}};
      irq_ena_reg <= {PDATA_SIZE{1'b0}};
    end else begin
      if (is_write_to_adr(psel, penable, pwrite, paddr, MODE)) begin
        mode_reg <= get_write_value(mode_reg, pwdata, pstrb);
      end
      if (is_write_to_adr(psel, penable, pwrite, paddr, DIRECTION)) begin
        dir_reg <= get_write_value(dir_reg, pwdata, pstrb);
      end
      if (is_write_to_adr(
          psel, penable, pwrite, paddr, OUTPUT
        ) || is_write_to_adr(
          psel, penable, pwrite, paddr, INPUT
        )) begin
        out_reg <= get_write_value(out_reg, pwdata, pstrb);
      end
      if (is_write_to_adr(psel, penable, pwrite, paddr, TR_TYPE)) begin
        tr_type_reg <= get_write_value(tr_type_reg, pwdata, pstrb);
      end
      if (is_write_to_adr(psel, penable, pwrite, paddr, TR_LVL0)) begin
        tr_lvl0_reg <= get_write_value(tr_lvl0_reg, pwdata, pstrb);
      end
      if (is_write_to_adr(psel, penable, pwrite, paddr, TR_LVL1)) begin
        tr_lvl1_reg <= get_write_value(tr_lvl1_reg, pwdata, pstrb);
      end
      if (is_write_to_adr(psel, penable, pwrite, paddr, TR_STAT)) begin
        tr_stat_reg <= get_clearonwrite_value(tr_stat_reg, pwdata, pstrb) | tr_status;
      end else begin
        tr_stat_reg <= tr_stat_reg | tr_status;
      end
      if (is_write_to_adr(psel, penable, pwrite, paddr, IRQ_ENA)) begin
        irq_ena_reg <= get_write_value(irq_ena_reg, pwdata, pstrb);
      end
    end
  end

  // APB Reads
  always @(posedge pclk or negedge presetn) begin : p_read_registers
    if (!presetn) begin
      prdata <= {PDATA_SIZE{1'b0}};
    end else if (psel && !pwrite) begin
      case (paddr)
        MODE:      prdata <= mode_reg;
        DIRECTION: prdata <= dir_reg;
        OUTPUT:    prdata <= out_reg;
        INPUT:     prdata <= in_reg;
        TR_TYPE:   prdata <= tr_type_reg;
        TR_LVL0:   prdata <= tr_lvl0_reg;
        TR_LVL1:   prdata <= tr_lvl1_reg;
        TR_STAT:   prdata <= tr_stat_reg;
        IRQ_ENA:   prdata <= irq_ena_reg;
        default:   prdata <= {PDATA_SIZE{1'b0}};
      endcase
    end
  end

  // Input synchroniser stages
  always @(posedge pclk or negedge presetn) begin : p_synchronize_inputs
    if (!presetn) begin
      for (loop_index = 0; loop_index < INPUT_STAGES; loop_index = loop_index + 1) begin
        input_regs[loop_index] <= {PDATA_SIZE{1'b0}};
      end
      in_reg <= {PDATA_SIZE{1'b0}};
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

  // Push-pull (mode=0) / Open-drain (mode=1) outputs and output enables
  always @(posedge pclk or negedge presetn) begin : p_drive_pads
    if (!presetn) begin
      gpio_o  <= {PDATA_SIZE{1'b0}};
      gpio_oe <= {PDATA_SIZE{1'b0}};
    end else begin
      for (loop_index = 0; loop_index < PDATA_SIZE; loop_index = loop_index + 1) begin
        gpio_o[loop_index]  <= mode_reg[loop_index] ? 1'b0 : out_reg[loop_index];
        gpio_oe[loop_index] <= dir_reg[loop_index] & ~(mode_reg[loop_index] ? out_reg[loop_index] : 1'b0);
      end
    end
  end

  // Edge / Level trigger detection
  always @(posedge pclk or negedge presetn) begin : p_detect_edges
    if (!presetn) begin
      tr_in_dly_reg       <= {PDATA_SIZE{1'b0}};
      tr_rising_edge_reg  <= {PDATA_SIZE{1'b0}};
      tr_falling_edge_reg <= {PDATA_SIZE{1'b0}};
    end else begin
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg & ~tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg & ~in_reg;
    end
  end

  // Select enabled edges or levels independently for each pin.
  always @(*) begin : p_select_triggers
    for (loop_index = 0; loop_index < PDATA_SIZE; loop_index = loop_index + 1) begin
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
  always @(posedge pclk or negedge presetn) begin : p_interrupt_request
    if (!presetn) begin
      irq_o <= 1'b0;
    end else begin
      irq_o <= |(irq_ena_reg & tr_stat_reg);
    end
  end

endmodule
