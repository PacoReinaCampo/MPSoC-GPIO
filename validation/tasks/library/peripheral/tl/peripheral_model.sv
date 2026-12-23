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
//              Tasks PERIPHERAL GPIO Model Interface         //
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

// Share TileLink timing and transfer signals between the testbench and the TileLink GPIO.
interface peripheral_design_if (
  // Reference clock for bus timing.
  input logic clk
);

  // TileLink transfer signals.
  logic                       rst_n;
  logic                       a_valid;
  logic                       a_ready;
  logic [                2:0] a_opcode;
  logic [                2:0] a_param;
  logic [  TL_SIZE_WIDTH-1:0] a_size;
  logic [TL_SOURCE_WIDTH-1:0] a_source;
  logic [  TL_ADDR_WIDTH-1:0] a_address;
  logic [  TL_MASK_WIDTH-1:0] a_mask;
  logic [  TL_DATA_WIDTH-1:0] a_data;
  logic                       a_corrupt;
  logic                       d_valid;
  logic                       d_ready;
  logic [                2:0] d_opcode;
  logic [                1:0] d_param;
  logic [  TL_SIZE_WIDTH-1:0] d_size;
  logic [TL_SOURCE_WIDTH-1:0] d_source;
  logic                       d_sink;
  logic                       d_denied;
  logic [  TL_DATA_WIDTH-1:0] d_data;
  logic                       d_corrupt;

  // GPIO pin data, direction controls and interrupt status.
  logic                     irq_o;
  logic [TL_DATA_WIDTH-1:0] gpio_i;
  logic [TL_DATA_WIDTH-1:0] gpio_o;
  logic [TL_DATA_WIDTH-1:0] gpio_oe;

  // Set idle bus values and hold reset across clock edges.
  task automatic reset_bus;
    rst_n     = 1'b0;
    a_valid   = 1'b0;
    a_opcode  = OPCODE_TL_A_GET;
    a_param   = 3'h0;
    a_size    = 2'd2;
    a_source  = '0;
    a_address = '0;
    a_mask    = '1;
    a_data    = '0;
    a_corrupt = 1'b0;
    d_ready   = 1'b1;
    gpio_i    = '0;
    repeat (2) @(negedge clk);
    rst_n = 1'b1;
    @(negedge clk);
  endtask

  // Write selected bytes and check the TileLink acknowledgement.
  task automatic put_transfer(input logic [TL_ADDR_WIDTH-1:0] addr,  // Bus address.
                              input logic [TL_MASK_WIDTH-1:0] mask,  // Selected byte lanes.
                              input logic [TL_DATA_WIDTH-1:0] data,  // Write data.
                              input logic exp_denied);  // Expected denial flag.
    @(negedge clk);
    a_valid   = 1'b1;
    a_opcode  = (&mask) ? OPCODE_TL_A_PUT_FULL_DATA : OPCODE_TL_A_PUT_PARTIAL_DATA;
    a_address = addr;
    a_mask    = mask;
    a_data    = data;
    a_source  = 4'h1;
    @(posedge clk);
    while (!a_ready) @(posedge clk);
    @(negedge clk);
    a_valid = 1'b0;
    @(posedge clk);
    while (!d_valid) @(posedge clk);
    if (d_denied !== exp_denied)
      $fatal(1, "TL GPIO put at %h got d_denied=%b, expected %b", addr, d_denied, exp_denied);
    @(negedge clk);
  endtask

  // Read one word and check the returned data and denial status.
  task automatic get_transfer(input logic [TL_ADDR_WIDTH-1:0] addr,  // Bus address.
                              input logic [TL_DATA_WIDTH-1:0] expected,  // Expected read data.
                              input logic exp_denied);  // Expected denial flag.
    @(negedge clk);
    a_valid   = 1'b1;
    a_opcode  = OPCODE_TL_A_GET;
    a_address = addr;
    a_mask    = 4'hF;
    a_source  = 4'h2;
    @(posedge clk);
    while (!a_ready) @(posedge clk);
    @(negedge clk);
    a_valid = 1'b0;
    @(posedge clk);
    while (!d_valid) @(posedge clk);
    if (d_denied !== exp_denied || (!exp_denied && d_data !== expected))
      $fatal(
        1,
        "TL GPIO get at %h returned %h (denied=%b), expected %h (denied=%b)",
        addr,
        d_data,
        d_denied,
        expected,
        exp_denied
      );
    @(negedge clk);
  endtask

  // Reset the TileLink GPIO and execute the directed transfer checks.
  task automatic run;
    // Complete reset before starting directed accesses.
    begin : blk_bus_reset
      reset_bus();  // Drive the idle bus values during reset.
    end

    put_transfer(32'h0000_0000, 4'b1111, 32'h0000_0000, 1'b0);
    put_transfer(32'h0000_0004, 4'b1111, 32'h0000_FFFF, 1'b0);
    put_transfer(32'h0000_0008, 4'b1111, 32'h1234_5678, 1'b0);
    get_transfer(32'h0000_0008, 32'h1234_5678, 1'b0);
    put_transfer(32'h0000_0008, 4'b0101, 32'h00AA_00BB, 1'b0);
    get_transfer(32'h0000_0008, 32'h12AA_56BB, 1'b0);
    if (gpio_o !== 32'h12AA_56BB || gpio_oe !== 32'h0000_FFFF)
      $fatal(1, "TL GPIO pin mismatch: gpio_o=%h gpio_oe=%h", gpio_o, gpio_oe);
    gpio_i = 32'hA5A5_5A5A;
    repeat (4) @(posedge clk);
    get_transfer(32'h0000_000C, 32'hA5A5_5A5A, 1'b0);
    get_transfer(32'h0000_0400, 32'h0000_0000, 1'b1);
  endtask
endinterface
