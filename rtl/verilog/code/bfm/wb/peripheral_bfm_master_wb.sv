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
//              Peripheral-BFM for MPSoC                                      //
//              Bus Functional Model for MPSoC                                //
//              WishBone Bus Interface                        //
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

import peripheral_wb_pkg::*;

// Provide initial levels for the Wishbone master outputs.
module peripheral_bfm_master_wb #(
  // Set the widths of the Wishbone interface fields.
  parameter WB_ADDR_WIDTH = 32,
  parameter WB_DATA_WIDTH = 32,
  parameter WB_SEL_WIDTH  = 4
) (
  // Wishbone clock, reset and bus signals.
  input  wire                     wb_clk_i,
  input  wire                     wb_rst_i,
  output reg  [WB_ADDR_WIDTH-1:0] wb_adr_i,
  output reg  [WB_DATA_WIDTH-1:0] wb_dat_i,
  output reg  [ WB_SEL_WIDTH-1:0] wb_sel_i,
  output reg                      wb_we_i,
  output reg                      wb_cyc_i,
  output reg                      wb_stb_i,
  output reg  [              2:0] wb_cti_i,
  output reg  [              1:0] wb_bte_i,
  input  wire [WB_DATA_WIDTH-1:0] wb_dat_o,
  input  wire                     wb_ack_o,
  input  wire                     wb_err_o,
  input  wire                     wb_rty_o
);

  // Initialize all driven outputs at time zero.
  initial begin : p_initialize_bus
    wb_adr_i = '0;
    wb_dat_i = '0;
    wb_sel_i = '0;
    wb_we_i  = '0;
    wb_cyc_i = '0;
    wb_stb_i = '0;
    wb_cti_i = '0;
    wb_bte_i = '0;
  end

endmodule  // peripheral_bfm_master_wb
