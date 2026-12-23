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
//              AMBA4 AHB-Lite Bus Interface                  //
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

import peripheral_ahb4_pkg::*;

// Share AHB-Lite timing and transfer signals between the testbench and the AHB-Lite GPIO.
interface peripheral_design_if (
  // Reference clock for bus timing.
  input logic hclk
);

  // AHB-Lite transfer signals.
  logic        hresetn;
  logic        hsel;
  logic [31:0] haddr;
  logic [ 1:0] htrans;
  logic        hwrite;
  logic [ 2:0] hsize;
  logic [ 2:0] hburst;
  logic [ 3:0] hprot;
  logic        hmastlock;
  logic [31:0] hwdata;
  logic        hready;
  logic        hreadyout;
  logic        hresp;
  logic [31:0] hrdata;

  // GPIO pin data, direction controls and interrupt status.
  logic        irq_o;
  logic [31:0] gpio_i;
  logic [31:0] gpio_o;
  logic [31:0] gpio_oe;

  // Set idle bus values and hold reset across clock edges.
  task automatic reset_bus;
    hresetn   = 1'b0;
    hsel      = 1'b0;
    haddr     = 32'h0;
    htrans    = HTRANS_IDLE;
    hwrite    = 1'b0;
    hsize     = HSIZE_WORD;
    hburst    = HBURST_SINGLE;
    hprot     = HPROT_DATA;
    hmastlock = 1'b0;
    hwdata    = 32'h0;
    hready    = 1'b1;
    gpio_i    = 32'h0;
    repeat (2) @(negedge hclk);
    hresetn = 1'b1;
    @(negedge hclk);
  endtask

  // Issue a write using the AHB-Lite transfer timing.
  task automatic write_transfer(input logic [31:0] address,  // Bus address.
                                input logic [31:0] data,  // Write data.
                                input logic [2:0] size);  // Encoded transfer size.
    @(negedge hclk);
    hsel   = 1'b1;
    haddr  = address;
    htrans = HTRANS_NONSEQ;
    hwrite = 1'b1;
    hsize  = size;
    hready = hreadyout;
    @(posedge hclk);
    @(negedge hclk);
    hsel   = 1'b0;
    htrans = HTRANS_IDLE;
    hwdata = data;
    hready = hreadyout;
    @(posedge hclk);
    if (hreadyout !== 1'b1 || hresp !== HRESP_OKAY)
      $fatal(1, "AHB4 GPIO write at %h failed (hreadyout=%b hresp=%b)", address, hreadyout, hresp);
  endtask

  // Check the AHB-Lite readback against the expected data.
  task automatic read_transfer(input logic [31:0] address,  // Bus address.
                               input logic [31:0] expected);  // Expected read data.
    @(negedge hclk);
    hsel   = 1'b1;
    haddr  = address;
    htrans = HTRANS_NONSEQ;
    hwrite = 1'b0;
    hsize  = HSIZE_WORD;
    hready = hreadyout;
    @(posedge hclk);
    @(negedge hclk);
    hsel   = 1'b0;
    htrans = HTRANS_IDLE;
    hready = hreadyout;
    @(posedge hclk);
    if (hreadyout !== 1'b1 || hresp !== HRESP_OKAY || hrdata !== expected)
      $fatal(1, "AHB4 GPIO read at %h returned %h (resp=%b), expected %h", address, hrdata, hresp, expected);
  endtask

  // Check the error response for an invalid address.
  task automatic check_error(
    /* Bus address. */ input logic [31:0] address);
    @(negedge hclk);
    hsel   = 1'b1;
    haddr  = address;
    htrans = HTRANS_NONSEQ;
    hwrite = 1'b0;
    hsize  = HSIZE_WORD;
    hready = 1'b1;
    @(posedge hclk);
    @(negedge hclk);
    hsel   = 1'b0;
    htrans = HTRANS_IDLE;
    if (hreadyout !== 1'b0 || hresp !== HRESP_ERROR)
      $fatal(1, "AHB4 GPIO error beat 1 failed at %h (hreadyout=%b hresp=%b)", address, hreadyout, hresp);
    @(posedge hclk);
    @(negedge hclk);
    if (hreadyout !== 1'b1 || hresp !== HRESP_ERROR)
      $fatal(1, "AHB4 GPIO error beat 2 failed at %h (hreadyout=%b hresp=%b)", address, hreadyout, hresp);
    @(posedge hclk);
  endtask

  // Reset the AHB-Lite GPIO and execute the directed transfer checks.
  task automatic run;
    // Complete reset before starting directed accesses.
    begin : blk_bus_reset
      reset_bus();  // Drive the idle bus values during reset.
    end

    // Configure push-pull direction and output value
    write_transfer(32'h0000_0000, 32'h0000_0000, HSIZE_WORD);
    write_transfer(32'h0000_0004, 32'h0000_FFFF, HSIZE_WORD);
    write_transfer(32'h0000_0008, 32'h1234_5678, HSIZE_WORD);
    read_transfer(32'h0000_0004, 32'h0000_FFFF);
    read_transfer(32'h0000_0008, 32'h1234_5678);
    // Byte and halfword updates on OUTPUT register
    write_transfer(32'h0000_0009, 32'h0000_EF00, HSIZE_BYTE);
    read_transfer(32'h0000_0008, 32'h1234_EF78);
    write_transfer(32'h0000_000A, 32'hBEEF_0000, HSIZE_HWORD);
    read_transfer(32'h0000_0008, 32'hBEEF_EF78);
    // External GPIO pins check
    if (gpio_o !== 32'hBEEF_EF78 || gpio_oe !== 32'h0000_FFFF)
      $fatal(1, "AHB4 GPIO pin mismatch: gpio_o=%h gpio_oe=%h", gpio_o, gpio_oe);
    // Synchronized input readback
    gpio_i = 32'hA5A5_5A5A;
    repeat (4) @(posedge hclk);
    read_transfer(32'h0000_000C, 32'hA5A5_5A5A);
    // Out-of-range error check
    check_error(32'h0000_0400);
  endtask
endinterface
