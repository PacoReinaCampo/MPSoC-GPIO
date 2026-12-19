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
//              Network on Chip for MPSoC                                     //
//              BB Bus Interface                                              //
//                                                                            //
////////////////////////////////////////////////////////////////////////////////
// Copyright (c) 2018-2026 by the author(s)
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

module peripheral_gpio_bb_verilog (
  // Common and peripheral signals
  output wire         irq_port1,
  output wire         irq_port2,
  output wire [  7:0] p1_dout,
  output wire [  7:0] p1_dout_en,
  output wire [  7:0] p1_sel,
  output wire [  7:0] p2_dout,
  output wire [  7:0] p2_dout_en,
  output wire [  7:0] p2_sel,
  output wire [  7:0] p3_dout,
  output wire [  7:0] p3_dout_en,
  output wire [  7:0] p3_sel,
  output wire [  7:0] p4_dout,
  output wire [  7:0] p4_dout_en,
  output wire [  7:0] p4_sel,
  output wire [  7:0] p5_dout,
  output wire [  7:0] p5_dout_en,
  output wire [  7:0] p5_sel,
  output wire [  7:0] p6_dout,
  output wire [  7:0] p6_dout_en,
  output wire [  7:0] p6_sel,
  output wire [  7:0] p1dir,
  output wire [  7:0] p1ifg,
  input  wire         mclk,
  input  wire [  7:0] p1_din,
  input  wire [  7:0] p2_din,
  input  wire [  7:0] p3_din,
  input  wire [  7:0] p4_din,
  input  wire [  7:0] p5_din,
  input  wire [  7:0] p6_din,
  input  wire         puc_rst,

  // BB slave interface
  output wire [ 15:0] s_bb_dout,
  input  wire [ 13:0] s_bb_addr,
  input  wire [ 15:0] s_bb_din,
  input  wire         s_bb_en,
  input  wire [  1:0] s_bb_we
);

  peripheral_gpio_bb u_peripheral (
    .irq_port1              (irq_port1),
    .irq_port2              (irq_port2),
    .p1_dout                (p1_dout),
    .p1_dout_en             (p1_dout_en),
    .p1_sel                 (p1_sel),
    .p2_dout                (p2_dout),
    .p2_dout_en             (p2_dout_en),
    .p2_sel                 (p2_sel),
    .p3_dout                (p3_dout),
    .p3_dout_en             (p3_dout_en),
    .p3_sel                 (p3_sel),
    .p4_dout                (p4_dout),
    .p4_dout_en             (p4_dout_en),
    .p4_sel                 (p4_sel),
    .p5_dout                (p5_dout),
    .p5_dout_en             (p5_dout_en),
    .p5_sel                 (p5_sel),
    .p6_dout                (p6_dout),
    .p6_dout_en             (p6_dout_en),
    .p6_sel                 (p6_sel),
    .per_dout               (s_bb_dout),
    .p1dir                  (p1dir),
    .p1ifg                  (p1ifg),
    .mclk                   (mclk),
    .p1_din                 (p1_din),
    .p2_din                 (p2_din),
    .p3_din                 (p3_din),
    .p4_din                 (p4_din),
    .p5_din                 (p5_din),
    .p6_din                 (p6_din),
    .per_addr               (s_bb_addr),
    .per_din                (s_bb_din),
    .per_en                 (s_bb_en),
    .per_we                 (s_bb_we),
    .puc_rst                (puc_rst)
  );

endmodule
