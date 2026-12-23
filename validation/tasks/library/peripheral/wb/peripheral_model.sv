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
//              WishBone Bus Interface                        //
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

import peripheral_wb_pkg::*;

// Share Wishbone timing and transfer signals between the testbench and the Wishbone GPIO.
interface peripheral_design_if (
  // Reference clock for bus timing.
  input logic wb_clk_i
);

  // Wishbone transfer signals.
  logic        wb_rst_i;
  logic        wb_cyc_i;
  logic [ 7:0] wb_adr_i;
  logic [31:0] wb_dat_i;
  logic [ 3:0] wb_sel_i;
  logic        wb_we_i;
  logic        wb_stb_i;
  logic [31:0] wb_dat_o;
  logic        wb_ack_o;
  logic        wb_err_o;
  logic        wb_inta_o;
  logic [31:0] aux_i;
  logic [31:0] ext_pad_i;
  logic [31:0] ext_pad_o;
  logic [31:0] ext_padoe_o;

  // Set idle bus values and hold reset across clock edges.
  task automatic reset_bus;
    wb_rst_i  = 1'b1;
    wb_cyc_i  = 1'b0;
    wb_adr_i  = 8'h0;
    wb_dat_i  = 32'h0;
    wb_sel_i  = 4'h0;
    wb_we_i   = READING;
    wb_stb_i  = 1'b0;
    aux_i     = 32'h0;
    ext_pad_i = 32'h0;
    repeat (2) @(negedge wb_clk_i);
    wb_rst_i = 1'b0;
    @(negedge wb_clk_i);
  endtask

  // Issue a write using the Wishbone transfer timing.
  task automatic write_transfer(input logic [7:0] addr,  // Bus address.
                                input logic [3:0] sel,  // Selected byte lanes.
                                input logic [31:0] data,  // Write data.
                                input logic exp_err);  // Expected error flag.
    @(negedge wb_clk_i);
    wb_adr_i = addr;
    wb_dat_i = data;
    wb_sel_i = sel;
    wb_we_i  = WRITING;
    wb_cyc_i = 1'b1;
    wb_stb_i = 1'b1;
    @(posedge wb_clk_i);
    while (!wb_ack_o && !wb_err_o) @(posedge wb_clk_i);
    if (wb_err_o !== exp_err) $fatal(1, "WB GPIO write at %h got err=%b, expected %b", addr, wb_err_o, exp_err);
    @(negedge wb_clk_i);
    wb_cyc_i = 1'b0;
    wb_stb_i = 1'b0;
    wb_we_i  = READING;
  endtask

  // Check the Wishbone readback against the expected data.
  task automatic read_transfer(input logic [7:0] addr,  // Bus address.
                               input logic [3:0] sel,  // Selected byte lanes.
                               input logic [31:0] expected,  // Expected read data.
                               input logic exp_err);  // Expected error flag.
    @(negedge wb_clk_i);
    wb_adr_i = addr;
    wb_dat_i = 32'h0;
    wb_sel_i = sel;
    wb_we_i  = READING;
    wb_cyc_i = 1'b1;
    wb_stb_i = 1'b1;
    @(posedge wb_clk_i);
    while (!wb_ack_o && !wb_err_o) @(posedge wb_clk_i);
    if (wb_err_o !== exp_err || (!exp_err && wb_dat_o !== expected))
      $fatal(
        1, "WB GPIO read at %h returned %h (err=%b), expected %h (err=%b)", addr, wb_dat_o, wb_err_o, expected, exp_err
      );
    @(negedge wb_clk_i);
    wb_cyc_i = 1'b0;
    wb_stb_i = 1'b0;
  endtask

  // Reset the Wishbone GPIO and execute the directed transfer checks.
  task automatic run;
    // Complete reset before starting directed accesses.
    begin : blk_bus_reset
      reset_bus();  // Drive the idle bus values during reset.
    end

    write_transfer(8'h08, 4'b1111, 32'h0000_FFFF, 1'b0);
    write_transfer(8'h04, 4'b1111, 32'h1234_5678, 1'b0);
    read_transfer(8'h08, 4'b1111, 32'h0000_FFFF, 1'b0);
    read_transfer(8'h04, 4'b1111, 32'h1234_5678, 1'b0);
    if (ext_pad_o !== 32'h1234_5678 || ext_padoe_o !== 32'h0000_FFFF)
      $fatal(1, "WB GPIO pin mismatch: ext_pad_o=%h ext_padoe_o=%h", ext_pad_o, ext_padoe_o);
    ext_pad_i = 32'hA5A5_5A5A;
    repeat (2) @(posedge wb_clk_i);
    read_transfer(8'h00, 4'b1111, 32'hA5A5_5A5A, 1'b0);
    // Non-32-bit select generates wb_err_o
    read_transfer(8'h04, 4'b0001, 32'h0000_0000, 1'b1);
  endtask
endinterface
