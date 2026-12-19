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

module peripheral_gpio_apb4 #(
  parameter PDATA_SIZE = 8,  // must be a multiple of 8
  parameter PADDR_SIZE = 4
) (
  input                         PRESETn,
  input                         PCLK,
  input                         PSEL,
  input                         PENABLE,
  input      [PADDR_SIZE  -1:0] PADDR,
  input                         PWRITE,
  input      [PDATA_SIZE/8-1:0] PSTRB,
  input      [PDATA_SIZE  -1:0] PWDATA,
  output reg [PDATA_SIZE  -1:0] PRDATA,
  output                        PREADY,
  output                        PSLVERR,

  output reg irq_o,

  input      [PDATA_SIZE  -1:0] gpio_i,
  output reg [PDATA_SIZE  -1:0] gpio_o,
  output reg [PDATA_SIZE  -1:0] gpio_oe
);

  //////////////////////////////////////////////////////////////////////////////
  // Constants
  //////////////////////////////////////////////////////////////////////////////

  localparam [PADDR_SIZE-1:0] MODE      = 0;
  localparam [PADDR_SIZE-1:0] DIRECTION = 1;
  localparam [PADDR_SIZE-1:0] OUTPUT    = 2;
  localparam [PADDR_SIZE-1:0] INPUT     = 3;
  localparam [PADDR_SIZE-1:0] TR_TYPE   = 4;
  localparam [PADDR_SIZE-1:0] TR_LVL0   = 5;
  localparam [PADDR_SIZE-1:0] TR_LVL1   = 6;
  localparam [PADDR_SIZE-1:0] TR_STAT   = 7;
  localparam [PADDR_SIZE-1:0] IRQ_ENA   = 8;

  // Number of synchronisation flipflop stages on GPIO inputs
  localparam INPUT_STAGES = 2;
  localparam STRB_SIZE    = PDATA_SIZE / 8;

  //////////////////////////////////////////////////////////////////////////////
  // Variables
  //////////////////////////////////////////////////////////////////////////////

  // Control registers
  reg  [PDATA_SIZE-1:0] mode_reg;
  reg  [PDATA_SIZE-1:0] dir_reg;
  reg  [PDATA_SIZE-1:0] out_reg;
  reg  [PDATA_SIZE-1:0] in_reg;
  reg  [PDATA_SIZE-1:0] tr_type_reg;
  reg  [PDATA_SIZE-1:0] tr_lvl0_reg;
  reg  [PDATA_SIZE-1:0] tr_lvl1_reg;
  reg  [PDATA_SIZE-1:0] tr_stat_reg;
  reg  [PDATA_SIZE-1:0] irq_ena_reg;

  // Trigger registers
  reg  [PDATA_SIZE-1:0] tr_in_dly_reg;
  reg  [PDATA_SIZE-1:0] tr_rising_edge_reg;
  reg  [PDATA_SIZE-1:0] tr_falling_edge_reg;
  reg  [PDATA_SIZE-1:0] tr_status;

  // Input synchroniser stages
  reg  [PDATA_SIZE-1:0] input_regs [0:INPUT_STAGES-1];

  integer n;

  //////////////////////////////////////////////////////////////////////////////
  // Functions
  //////////////////////////////////////////////////////////////////////////////

  // Is this a valid write access?
  function automatic is_write;
    input sel_i;
    input ena_i;
    input wr_i;
    begin
      is_write = sel_i & ena_i & wr_i;
    end
  endfunction

  // Is this a valid write to a specific address?
  function automatic is_write_to_adr;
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
    input [PDATA_SIZE-1:0] orig_val;
    input [PDATA_SIZE-1:0] wdata_i;
    input [STRB_SIZE -1:0] strb_i;
    integer idx;
    begin
      for (idx = 0; idx < STRB_SIZE; idx = idx + 1) begin
        get_write_value[idx*8 +: 8] = strb_i[idx] ? wdata_i[idx*8 +: 8] : orig_val[idx*8 +: 8];
      end
    end
  endfunction

  // Apply byte strobes for write-1-to-clear register
  function automatic [PDATA_SIZE-1:0] get_clearonwrite_value;
    input [PDATA_SIZE-1:0] orig_val;
    input [PDATA_SIZE-1:0] wdata_i;
    input [STRB_SIZE -1:0] strb_i;
    integer idx;
    begin
      for (idx = 0; idx < STRB_SIZE; idx = idx + 1) begin
        get_clearonwrite_value[idx*8 +: 8] = strb_i[idx] ? (orig_val[idx*8 +: 8] & ~wdata_i[idx*8 +: 8]) : orig_val[idx*8 +: 8];
      end
    end
  endfunction

  //////////////////////////////////////////////////////////////////////////////
  // Body
  //////////////////////////////////////////////////////////////////////////////

  // Zero-wait-state APB4 slave
  assign PREADY  = 1'b1;
  assign PSLVERR = 1'b0;

  // APB Writes
  always @(posedge PCLK or negedge PRESETn) begin
    if (!PRESETn) begin
      mode_reg    <= {PDATA_SIZE{1'b0}};
      dir_reg     <= {PDATA_SIZE{1'b0}};
      out_reg     <= {PDATA_SIZE{1'b0}};
      tr_type_reg <= {PDATA_SIZE{1'b0}};
      tr_lvl0_reg <= {PDATA_SIZE{1'b0}};
      tr_lvl1_reg <= {PDATA_SIZE{1'b0}};
      tr_stat_reg <= {PDATA_SIZE{1'b0}};
      irq_ena_reg <= {PDATA_SIZE{1'b0}};
    end else begin
      if (is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, MODE)) begin
        mode_reg <= get_write_value(mode_reg, PWDATA, PSTRB);
      end
      if (is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, DIRECTION)) begin
        dir_reg <= get_write_value(dir_reg, PWDATA, PSTRB);
      end
      if (is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, OUTPUT) ||
          is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, INPUT)) begin
        out_reg <= get_write_value(out_reg, PWDATA, PSTRB);
      end
      if (is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, TR_TYPE)) begin
        tr_type_reg <= get_write_value(tr_type_reg, PWDATA, PSTRB);
      end
      if (is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, TR_LVL0)) begin
        tr_lvl0_reg <= get_write_value(tr_lvl0_reg, PWDATA, PSTRB);
      end
      if (is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, TR_LVL1)) begin
        tr_lvl1_reg <= get_write_value(tr_lvl1_reg, PWDATA, PSTRB);
      end
      if (is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, TR_STAT)) begin
        tr_stat_reg <= get_clearonwrite_value(tr_stat_reg, PWDATA, PSTRB) | tr_status;
      end else begin
        tr_stat_reg <= tr_stat_reg | tr_status;
      end
      if (is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, IRQ_ENA)) begin
        irq_ena_reg <= get_write_value(irq_ena_reg, PWDATA, PSTRB);
      end
    end
  end

  // APB Reads
  always @(posedge PCLK or negedge PRESETn) begin
    if (!PRESETn) begin
      PRDATA <= {PDATA_SIZE{1'b0}};
    end else if (PSEL && !PWRITE) begin
      case (PADDR)
        MODE:      PRDATA <= mode_reg;
        DIRECTION: PRDATA <= dir_reg;
        OUTPUT:    PRDATA <= out_reg;
        INPUT:     PRDATA <= in_reg;
        TR_TYPE:   PRDATA <= tr_type_reg;
        TR_LVL0:   PRDATA <= tr_lvl0_reg;
        TR_LVL1:   PRDATA <= tr_lvl1_reg;
        TR_STAT:   PRDATA <= tr_stat_reg;
        IRQ_ENA:   PRDATA <= irq_ena_reg;
        default:   PRDATA <= {PDATA_SIZE{1'b0}};
      endcase
    end
  end

  // Input synchroniser stages
  always @(posedge PCLK or negedge PRESETn) begin
    if (!PRESETn) begin
      for (n = 0; n < INPUT_STAGES; n = n + 1) begin
        input_regs[n] <= {PDATA_SIZE{1'b0}};
      end
      in_reg <= {PDATA_SIZE{1'b0}};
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

  // Push-pull (mode=0) / Open-drain (mode=1) outputs and output enables
  always @(posedge PCLK or negedge PRESETn) begin
    if (!PRESETn) begin
      gpio_o  <= {PDATA_SIZE{1'b0}};
      gpio_oe <= {PDATA_SIZE{1'b0}};
    end else begin
      for (n = 0; n < PDATA_SIZE; n = n + 1) begin
        gpio_o[n]  <= mode_reg[n] ? 1'b0 : out_reg[n];
        gpio_oe[n] <= dir_reg[n] & ~(mode_reg[n] ? out_reg[n] : 1'b0);
      end
    end
  end

  // Edge / Level trigger detection
  always @(posedge PCLK or negedge PRESETn) begin
    if (!PRESETn) begin
      tr_in_dly_reg       <= {PDATA_SIZE{1'b0}};
      tr_rising_edge_reg  <= {PDATA_SIZE{1'b0}};
      tr_falling_edge_reg <= {PDATA_SIZE{1'b0}};
    end else begin
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg & ~tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg & ~in_reg;
    end
  end

  always @(*) begin
    for (n = 0; n < PDATA_SIZE; n = n + 1) begin
      if (tr_type_reg[n]) begin
        tr_status[n] = (tr_lvl0_reg[n] & tr_falling_edge_reg[n]) | (tr_lvl1_reg[n] & tr_rising_edge_reg[n]);
      end else begin
        tr_status[n] = (tr_lvl0_reg[n] & ~in_reg[n]) | (tr_lvl1_reg[n] & in_reg[n]);
      end
    end
  end

  // Interrupt output
  always @(posedge PCLK or negedge PRESETn) begin
    if (!PRESETn) begin
      irq_o <= 1'b0;
    end else begin
      irq_o <= |(irq_ena_reg & tr_stat_reg);
    end
  end

endmodule
