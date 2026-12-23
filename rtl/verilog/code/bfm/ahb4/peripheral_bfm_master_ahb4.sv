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
//              AMBA4 AHB-Lite Bus Interface                  //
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

// Provide initial levels for the AHB4 master outputs.
module peripheral_bfm_master_ahb4 #(
  // Set the widths of the AHB4 interface fields.
  parameter HADDR_SIZE = 32,
  parameter HDATA_SIZE = 32
) (
  // AHB4 clock, reset and bus signals.
  input  wire                  hresetn,
  input  wire                  hclk,
  output reg                   hsel,
  output reg  [HADDR_SIZE-1:0] haddr,
  output reg  [HDATA_SIZE-1:0] hwdata,
  input  wire [HDATA_SIZE-1:0] hrdata,
  output reg                   hwrite,
  output reg  [           2:0] hsize,
  output reg  [           2:0] hburst,
  output reg  [           3:0] hprot,
  output reg  [           1:0] htrans,
  output reg                   hmastlock,
  input  wire                  hready,
  input  wire                  hresp
);

  // Initialize all driven outputs at time zero.
  initial begin : p_initialize_bus
    hsel      = '0;
    haddr     = '0;
    hwdata    = '0;
    hwrite    = '0;
    hsize     = '0;
    hburst    = '0;
    hprot     = '0;
    htrans    = '0;
    hmastlock = '0;
  end

endmodule  // peripheral_bfm_master_ahb4
