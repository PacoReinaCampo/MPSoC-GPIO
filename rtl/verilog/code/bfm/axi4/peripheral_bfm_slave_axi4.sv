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

// Provide initial levels for the AXI4 slave outputs.
module peripheral_bfm_slave_axi4 #(
  // Set the widths of the AXI4 interface fields.
  parameter ID_WIDTH   = 4,
  parameter ADDR_WIDTH = 32,
  parameter DATA_WIDTH = 32,
  parameter STRB_WIDTH = 4
) (
  // AXI4 clock, reset and bus signals.
  input  wire                  aclk,
  input  wire                  aresetn,
  input  wire [  ID_WIDTH-1:0] awid,
  input  wire [ADDR_WIDTH-1:0] awaddr,
  input  wire [           7:0] awlen,
  input  wire [           2:0] awsize,
  input  wire [           1:0] awburst,
  input  wire                  awlock,
  input  wire [           3:0] awcache,
  input  wire [           2:0] awprot,
  input  wire [           3:0] awqos,
  input  wire [           3:0] awregion,
  input  wire                  awvalid,
  output reg                   awready,
  input  wire [DATA_WIDTH-1:0] wdata,
  input  wire [STRB_WIDTH-1:0] wstrb,
  input  wire                  wlast,
  input  wire                  wvalid,
  output reg                   wready,
  output reg  [  ID_WIDTH-1:0] bid,
  output reg  [           1:0] bresp,
  output reg                   bvalid,
  input  wire                  bready,
  input  wire [  ID_WIDTH-1:0] arid,
  input  wire [ADDR_WIDTH-1:0] araddr,
  input  wire [           7:0] arlen,
  input  wire [           2:0] arsize,
  input  wire [           1:0] arburst,
  input  wire                  arlock,
  input  wire [           3:0] arcache,
  input  wire [           2:0] arprot,
  input  wire [           3:0] arqos,
  input  wire [           3:0] arregion,
  input  wire                  arvalid,
  output reg                   arready,
  output reg  [  ID_WIDTH-1:0] rid,
  output reg  [DATA_WIDTH-1:0] rdata,
  output reg  [           1:0] rresp,
  output reg                   rlast,
  output reg                   rvalid,
  input  wire                  rready
);

  // Initialize all driven outputs at time zero.
  initial begin : p_initialize_bus
    awready = '0;
    wready  = '0;
    bid     = '0;
    bresp   = '0;
    bvalid  = '0;
    arready = '0;
    rid     = '0;
    rdata   = '0;
    rresp   = '0;
    rlast   = '0;
    rvalid  = '0;
  end

endmodule  // peripheral_bfm_slave_axi4
