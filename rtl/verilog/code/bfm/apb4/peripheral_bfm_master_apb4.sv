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
//              AMBA4 APB-Lite Bus Interface                  //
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

import peripheral_apb4_pkg::*;

// Provide initial levels for the APB4 master outputs.
module peripheral_bfm_master_apb4 #(
  // Set the widths of the APB4 interface fields.
  parameter PADDR_SIZE = 32,
  parameter PDATA_SIZE = 32
) (
  // APB4 clock, reset and bus signals.
  input  wire                    presetn,
  input  wire                    pclk,
  output reg                     psel,
  output reg                     penable,
  output reg  [  PADDR_SIZE-1:0] paddr,
  output reg  [             2:0] pprot,
  output reg                     pwrite,
  output reg  [PDATA_SIZE/8-1:0] pstrb,
  output reg  [  PDATA_SIZE-1:0] pwdata,
  input  wire [  PDATA_SIZE-1:0] prdata,
  input  wire                    pready,
  input  wire                    pslverr
);

  // Initialize all driven outputs at time zero.
  initial begin : p_initialize_bus
    psel    = '0;
    penable = '0;
    paddr   = '0;
    pprot   = '0;
    pwrite  = '0;
    pstrb   = '0;
    pwdata  = '0;
  end

endmodule  // peripheral_bfm_master_apb4
