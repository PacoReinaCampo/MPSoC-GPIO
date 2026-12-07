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
//              AMBA4 APB-Lite Bus Interface                  //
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

import peripheral_apb4_pkg::*;

interface peripheral_design_if (
  input logic pclk
);
  logic                    presetn;
  logic                    psel;
  logic                    penable;
  logic [PADDR_SIZE  -1:0] paddr;
  logic                    pwrite;
  logic [PSTRB_SIZE  -1:0] pstrb;
  logic [PDATA_SIZE  -1:0] pwdata;
  logic [PDATA_SIZE  -1:0] prdata;
  logic                    pready;
  logic                    pslverr;
  logic                    irq_o;
  logic [PDATA_SIZE  -1:0] gpio_i;
  logic [PDATA_SIZE  -1:0] gpio_o;
  logic [PDATA_SIZE  -1:0] gpio_oe;

  task automatic reset_bus;
    presetn = 1'b0;
    psel    = 1'b0;
    penable = 1'b0;
    paddr   = '0;
    pwrite  = 1'b0;
    pstrb   = '0;
    pwdata  = '0;
    gpio_i  = '0;
    repeat (2) @(negedge pclk);
    presetn = 1'b1;
    @(negedge pclk);
  endtask

  task automatic write_transfer(input logic [PADDR_SIZE-1:0] address, input logic [PDATA_SIZE-1:0] data, input logic [PSTRB_SIZE-1:0] strb);
    @(negedge pclk);
    psel    = 1'b1;
    penable = 1'b0;
    pwrite  = 1'b1;
    paddr   = address;
    pstrb   = strb;
    pwdata  = data;
    @(posedge pclk);
    @(negedge pclk);
    penable = 1'b1;
    @(posedge pclk);
    if (pready !== 1'b1 || pslverr !== 1'b0)
      $fatal(1, "APB4 GPIO write at %h failed (pready=%b pslverr=%b)", address, pready, pslverr);
    @(negedge pclk);
    psel    = 1'b0;
    penable = 1'b0;
    pwrite  = 1'b0;
  endtask

  task automatic read_transfer(input logic [PADDR_SIZE-1:0] address, input logic [PDATA_SIZE-1:0] expected);
    @(negedge pclk);
    psel    = 1'b1;
    penable = 1'b0;
    pwrite  = 1'b0;
    paddr   = address;
    pstrb   = '0;
    @(posedge pclk);
    @(negedge pclk);
    penable = 1'b1;
    @(posedge pclk);
    if (pready !== 1'b1 || prdata !== expected)
      $fatal(1, "APB4 GPIO read at %h returned %h, expected %h", address, prdata, expected);
    @(negedge pclk);
    psel    = 1'b0;
    penable = 1'b0;
  endtask

  task automatic run;
    reset_bus();
    write_transfer(32'h0000_0000, 32'h0000_0000, 4'b1111);
    write_transfer(32'h0000_0001, 32'h0000_FFFF, 4'b1111);
    write_transfer(32'h0000_0002, 32'h1234_5678, 4'b1111);
    read_transfer (32'h0000_0001, 32'h0000_FFFF);
    read_transfer (32'h0000_0002, 32'h1234_5678);
    // Partial byte-strobe update
    write_transfer(32'h0000_0002, 32'h00AA_00BB, 4'b0101);
    read_transfer (32'h0000_0002, 32'h12AA_56BB);
    // External GPIO pins check
    if (gpio_o !== 32'h12AA_56BB || gpio_oe !== 32'h0000_FFFF)
      $fatal(1, "APB4 GPIO pin mismatch: gpio_o=%h gpio_oe=%h", gpio_o, gpio_oe);
    // Synchronized input readback
    gpio_i = 32'hA5A5_5A5A;
    repeat (4) @(posedge pclk);
    read_transfer (32'h0000_0003, 32'hA5A5_5A5A);
    // Out-of-range read returns 0
    read_transfer (32'h0000_000F, 32'h0000_0000);
  endtask
endinterface
