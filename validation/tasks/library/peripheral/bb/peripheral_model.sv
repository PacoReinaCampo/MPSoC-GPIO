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

  // Set idle bus values and hold reset across clock edges.
  task automatic reset_bus;
    puc_rst  = 1'b1;
    per_addr = 14'h0;
    per_din  = 16'h0;
    per_en   = 1'b0;
    per_we   = 2'b00;
    p1_din   = 8'h0;
    p2_din   = 8'h0;
    p3_din   = 8'h0;
    p4_din   = 8'h0;
    p5_din   = 8'h0;
    p6_din   = 8'h0;
    repeat (2) @(negedge mclk);
    puc_rst = 1'b0;
    @(negedge mclk);
  endtask

  // Issue a write using the Backbone transfer timing.
  task automatic write_transfer(input logic [13:0] addr,  // Bus address.
                                input logic [1:0] we,  // Byte write enables.
                                input logic [15:0] data);  // Write data.
    @(negedge mclk);
    per_en   = 1'b1;
    per_we   = we;
    per_addr = addr;
    per_din  = data;
    @(posedge mclk);
    @(negedge mclk);
    per_en = 1'b0;
    per_we = 2'b00;
  endtask

  // Check the Backbone readback against the expected data.
  task automatic read_transfer(input logic [13:0] addr,  // Bus address.
                               input logic [15:0] expected);  // Expected read data.
    @(negedge mclk);
    per_en   = 1'b1;
    per_we   = 2'b00;
    per_addr = addr;
    @(posedge mclk);
    if (per_dout !== expected) $fatal(1, "BB GPIO read at %h returned %h, expected %h", addr, per_dout, expected);
    @(negedge mclk);
    per_en = 1'b0;
  endtask

  // Reset the Backbone GPIO and execute the directed transfer checks.
  task automatic run;
    // Complete reset before starting directed accesses.
    begin : blk_bus_reset
      reset_bus();  // Drive the idle bus values during reset.
    end

    // P1OUT=0x21 (word 0x10 hi), P1DIR=0x22 (word 0x11 lo), P1SEL=0x26 (word 0x13 lo)
    write_transfer(14'h0010, 2'b10, 16'hA500);
    write_transfer(14'h0011, 2'b01, 16'h00FF);
    write_transfer(14'h0013, 2'b01, 16'h003C);
    read_transfer(14'h0010, 16'hA500);
    read_transfer(14'h0011, 16'h00FF);
    read_transfer(14'h0013, 16'h003C);
    if (p1_dout !== 8'hA5 || p1_dout_en !== 8'hFF || p1_sel !== 8'h3C)
      $fatal(1, "BB GPIO P1 pin mismatch: dout=%h en=%h sel=%h", p1_dout, p1_dout_en, p1_sel);
    p1_din = 8'h5A;
    repeat (4) @(posedge mclk);
    read_transfer(14'h0010, 16'hA55A);
    // Unmapped address returns 0
    read_transfer(14'h0000, 16'h0000);
  endtask
endinterface
