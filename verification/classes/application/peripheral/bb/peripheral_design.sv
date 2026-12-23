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
//              Classes PERIPHERAL GPIO Design Wrapper        //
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

import peripheral_bb_pkg::*;

// Expose the Backbone GPIO signals to the testbench.
module peripheral_design (
  // Clock and reset for bus transfers.
  input  logic        mclk,
  input  logic        puc_rst,
  // Backbone request and response signals.
  input  logic [13:0] per_addr,
  input  logic [15:0] per_din,
  input  logic        per_en,
  input  logic [ 1:0] per_we,
  output logic [15:0] per_dout,
  // GPIO pin data, direction controls and interrupt status.
  input  logic [ 7:0] p1_din,
  input  logic [ 7:0] p2_din,
  input  logic [ 7:0] p3_din,
  input  logic [ 7:0] p4_din,
  input  logic [ 7:0] p5_din,
  input  logic [ 7:0] p6_din,
  output logic [ 7:0] p1_dout,
  output logic [ 7:0] p1_dout_en,
  output logic [ 7:0] p1_sel,
  output logic [ 7:0] p2_dout,
  output logic [ 7:0] p2_dout_en,
  output logic [ 7:0] p2_sel,
  output logic [ 7:0] p3_dout,
  output logic [ 7:0] p3_dout_en,
  output logic [ 7:0] p3_sel,
  output logic [ 7:0] p4_dout,
  output logic [ 7:0] p4_dout_en,
  output logic [ 7:0] p4_sel,
  output logic [ 7:0] p5_dout,
  output logic [ 7:0] p5_dout_en,
  output logic [ 7:0] p5_sel,
  output logic [ 7:0] p6_dout,
  output logic [ 7:0] p6_dout_en,
  output logic [ 7:0] p6_sel,
  output logic [ 7:0] p1dir,
  output logic [ 7:0] p1ifg,
  output logic        irq_port1,
  output logic        irq_port2
);

  // Pass the testbench bus and GPIO pins through to the peripheral.
  peripheral_gpio_bb u_dut (
    .irq_port1 (irq_port1),
    .irq_port2 (irq_port2),
    .p1_dout   (p1_dout),
    .p1_dout_en(p1_dout_en),
    .p1_sel    (p1_sel),
    .p2_dout   (p2_dout),
    .p2_dout_en(p2_dout_en),
    .p2_sel    (p2_sel),
    .p3_dout   (p3_dout),
    .p3_dout_en(p3_dout_en),
    .p3_sel    (p3_sel),
    .p4_dout   (p4_dout),
    .p4_dout_en(p4_dout_en),
    .p4_sel    (p4_sel),
    .p5_dout   (p5_dout),
    .p5_dout_en(p5_dout_en),
    .p5_sel    (p5_sel),
    .p6_dout   (p6_dout),
    .p6_dout_en(p6_dout_en),
    .p6_sel    (p6_sel),
    .per_dout  (per_dout),
    .p1dir     (p1dir),
    .p1ifg     (p1ifg),
    .mclk      (mclk),
    .p1_din    (p1_din),
    .p2_din    (p2_din),
    .p3_din    (p3_din),
    .p4_din    (p4_din),
    .p5_din    (p5_din),
    .p6_din    (p6_din),
    .per_addr  (per_addr),
    .per_din   (per_din),
    .per_en    (per_en),
    .per_we    (per_we),
    .puc_rst   (puc_rst)
  );
endmodule
