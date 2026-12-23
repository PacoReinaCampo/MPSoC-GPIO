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
//              AMBA4 AXI4 Bus Interface                      //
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

// Provide initial levels for the AXI4 master outputs.
module peripheral_bfm_master_axi4 #(
  // Set the widths of the AXI4 interface fields.
  parameter ID_WIDTH   = 4,
  parameter ADDR_WIDTH = 32,
  parameter DATA_WIDTH = 32,
  parameter STRB_WIDTH = 4
) (
  // AXI4 clock, reset and bus signals.
  input  wire                  aclk,
  input  wire                  aresetn,
  output reg  [  ID_WIDTH-1:0] awid,
  output reg  [ADDR_WIDTH-1:0] awaddr,
  output reg  [           7:0] awlen,
  output reg  [           2:0] awsize,
  output reg  [           1:0] awburst,
  output reg                   awlock,
  output reg  [           3:0] awcache,
  output reg  [           2:0] awprot,
  output reg  [           3:0] awqos,
  output reg  [           3:0] awregion,
  output reg                   awvalid,
  input  wire                  awready,
  output reg  [DATA_WIDTH-1:0] wdata,
  output reg  [STRB_WIDTH-1:0] wstrb,
  output reg                   wlast,
  output reg                   wvalid,
  input  wire                  wready,
  input  wire [  ID_WIDTH-1:0] bid,
  input  wire [           1:0] bresp,
  input  wire                  bvalid,
  output reg                   bready,
  output reg  [  ID_WIDTH-1:0] arid,
  output reg  [ADDR_WIDTH-1:0] araddr,
  output reg  [           7:0] arlen,
  output reg  [           2:0] arsize,
  output reg  [           1:0] arburst,
  output reg                   arlock,
  output reg  [           3:0] arcache,
  output reg  [           2:0] arprot,
  output reg  [           3:0] arqos,
  output reg  [           3:0] arregion,
  output reg                   arvalid,
  input  wire                  arready,
  input  wire [  ID_WIDTH-1:0] rid,
  input  wire [DATA_WIDTH-1:0] rdata,
  input  wire [           1:0] rresp,
  input  wire                  rlast,
  input  wire                  rvalid,
  output reg                   rready
);

  // Initialize all driven outputs at time zero.
  initial begin : p_initialize_bus
    awid     = '0;
    awaddr   = '0;
    awlen    = '0;
    awsize   = '0;
    awburst  = '0;
    awlock   = '0;
    awcache  = '0;
    awprot   = '0;
    awqos    = '0;
    awregion = '0;
    awvalid  = '0;
    wdata    = '0;
    wstrb    = '0;
    wlast    = '0;
    wvalid   = '0;
    bready   = '0;
    arid     = '0;
    araddr   = '0;
    arlen    = '0;
    arsize   = '0;
    arburst  = '0;
    arlock   = '0;
    arcache  = '0;
    arprot   = '0;
    arqos    = '0;
    arregion = '0;
    arvalid  = '0;
    rready   = '0;
  end

endmodule  // peripheral_bfm_master_axi4
