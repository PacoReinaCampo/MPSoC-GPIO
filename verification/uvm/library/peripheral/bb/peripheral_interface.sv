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
//              MPSoC-GPIO Verification                                       //
//              UVM PERIPHERAL GPIO Interface                 //
//              BackBone Bus Interface                        //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2022-2025 by the author(s)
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

// Share Backbone timing and transfer signals between the testbench and the Backbone GPIO.
interface peripheral_design_if (
  // Reference clock for bus timing.
  input logic mclk
);

  // Backbone transfer signals.
  logic        puc_rst;
  logic [13:0] per_addr;
  logic [15:0] per_din;
  logic        per_en;
  logic [ 1:0] per_we;
  logic [15:0] per_dout;

  // GPIO pin data, direction controls and interrupt status.
  logic [7:0] p1_din;
  logic [7:0] p2_din;
  logic [7:0] p3_din;
  logic [7:0] p4_din;
  logic [7:0] p5_din;
  logic [7:0] p6_din;
  logic [7:0] p1_dout;
  logic [7:0] p1_dout_en;
  logic [7:0] p1_sel;
  logic [7:0] p2_dout;
  logic [7:0] p2_dout_en;
  logic [7:0] p2_sel;
  logic [7:0] p3_dout;
  logic [7:0] p3_dout_en;
  logic [7:0] p3_sel;
  logic [7:0] p4_dout;
  logic [7:0] p4_dout_en;
  logic [7:0] p4_sel;
  logic [7:0] p5_dout;
  logic [7:0] p5_dout_en;
  logic [7:0] p5_sel;
  logic [7:0] p6_dout;
  logic [7:0] p6_dout_en;
  logic [7:0] p6_sel;
  logic [7:0] p1dir;
  logic [7:0] p1ifg;
  logic       irq_port1;
  logic       irq_port2;
endinterface
