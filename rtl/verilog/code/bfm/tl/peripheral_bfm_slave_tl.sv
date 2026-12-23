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
//              TileLink TL-UL Bus Interface                  //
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

// Provide initial levels for the TileLink slave outputs.
module peripheral_bfm_slave_tl #(
  // Set the widths of the TileLink interface fields.
  parameter ADDR_WIDTH   = 32,
  parameter DATA_WIDTH   = 32,
  parameter MASK_WIDTH   = 4,
  parameter SIZE_WIDTH   = 2,
  parameter SOURCE_WIDTH = 4
) (
  // TileLink clock, reset and bus signals.
  input  wire                    clk,
  input  wire                    rst_n,
  input  wire                    a_valid,
  output reg                     a_ready,
  input  wire [             2:0] a_opcode,
  input  wire [             2:0] a_param,
  input  wire [  SIZE_WIDTH-1:0] a_size,
  input  wire [SOURCE_WIDTH-1:0] a_source,
  input  wire [  ADDR_WIDTH-1:0] a_address,
  input  wire [  MASK_WIDTH-1:0] a_mask,
  input  wire [  DATA_WIDTH-1:0] a_data,
  input  wire                    a_corrupt,
  output reg                     d_valid,
  input  wire                    d_ready,
  output reg  [             2:0] d_opcode,
  output reg  [             1:0] d_param,
  output reg  [  SIZE_WIDTH-1:0] d_size,
  output reg  [SOURCE_WIDTH-1:0] d_source,
  output reg                     d_sink,
  output reg                     d_denied,
  output reg  [  DATA_WIDTH-1:0] d_data,
  output reg                     d_corrupt
);

  // Initialize all driven outputs at time zero.
  initial begin : p_initialize_bus
    a_ready   = '0;
    d_valid   = '0;
    d_opcode  = '0;
    d_param   = '0;
    d_size    = '0;
    d_source  = '0;
    d_sink    = '0;
    d_denied  = '0;
    d_data    = '0;
    d_corrupt = '0;
  end

endmodule  // peripheral_bfm_slave_tl
