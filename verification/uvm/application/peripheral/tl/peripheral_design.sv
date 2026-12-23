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
//              UVM PERIPHERAL GPIO Design Wrapper            //
//              TileLink TL-UL Bus Interface                  //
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

import peripheral_tl_pkg::*;

// Expose the TileLink GPIO signals to the testbench.
module peripheral_design (
  // Clock and reset for bus transfers.
  input  logic                       clk,
  input  logic                       rst_n,
  // TileLink request and response signals.
  input  logic                       a_valid,
  output logic                       a_ready,
  input  logic [                2:0] a_opcode,
  input  logic [                2:0] a_param,
  input  logic [  TL_SIZE_WIDTH-1:0] a_size,
  input  logic [TL_SOURCE_WIDTH-1:0] a_source,
  input  logic [  TL_ADDR_WIDTH-1:0] a_address,
  input  logic [  TL_MASK_WIDTH-1:0] a_mask,
  input  logic [  TL_DATA_WIDTH-1:0] a_data,
  input  logic                       a_corrupt,
  output logic                       d_valid,
  input  logic                       d_ready,
  output logic [                2:0] d_opcode,
  output logic [                1:0] d_param,
  output logic [  TL_SIZE_WIDTH-1:0] d_size,
  output logic [TL_SOURCE_WIDTH-1:0] d_source,
  output logic                       d_sink,
  output logic                       d_denied,
  output logic [  TL_DATA_WIDTH-1:0] d_data,
  output logic                       d_corrupt,
  // GPIO pin data, direction controls and interrupt status.
  output logic                       irq_o,
  input  logic [  TL_DATA_WIDTH-1:0] gpio_i,
  output logic [  TL_DATA_WIDTH-1:0] gpio_o,
  output logic [  TL_DATA_WIDTH-1:0] gpio_oe
);

  // Pass the testbench bus and GPIO pins through to the peripheral.
  peripheral_gpio_tl #(
    .ADDR_WIDTH  (TL_ADDR_WIDTH),
    .DATA_WIDTH  (TL_DATA_WIDTH),
    .MASK_WIDTH  (TL_MASK_WIDTH),
    .SIZE_WIDTH  (TL_SIZE_WIDTH),
    .SOURCE_WIDTH(TL_SOURCE_WIDTH)
  ) u_dut (
    .clk      (clk),
    .rst_n    (rst_n),
    .a_valid  (a_valid),
    .a_ready  (a_ready),
    .a_opcode (a_opcode),
    .a_param  (a_param),
    .a_size   (a_size),
    .a_source (a_source),
    .a_address(a_address),
    .a_mask   (a_mask),
    .a_data   (a_data),
    .a_corrupt(a_corrupt),
    .d_valid  (d_valid),
    .d_ready  (d_ready),
    .d_opcode (d_opcode),
    .d_param  (d_param),
    .d_size   (d_size),
    .d_source (d_source),
    .d_sink   (d_sink),
    .d_denied (d_denied),
    .d_data   (d_data),
    .d_corrupt(d_corrupt),
    .irq_o    (irq_o),
    .gpio_i   (gpio_i),
    .gpio_o   (gpio_o),
    .gpio_oe  (gpio_oe)
  );
endmodule
