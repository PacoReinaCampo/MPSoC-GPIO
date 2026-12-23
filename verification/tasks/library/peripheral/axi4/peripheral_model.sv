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
//              AMBA4 AXI4 Bus Interface                      //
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

import peripheral_axi4_pkg::*;

// Share AXI4 timing and transfer signals between the testbench and the AXI4 GPIO.
interface peripheral_design_if (
  // Reference clock for bus timing.
  input logic aclk
);

  // Active-low reset shared by the five AXI4 channels.
  logic aresetn;

  // Write address and burst attributes.
  logic [ 3:0] awid;
  logic [31:0] awaddr;
  logic [ 7:0] awlen;
  logic [ 2:0] awsize;
  logic [ 1:0] awburst;
  logic        awlock;
  logic [ 3:0] awcache;
  logic [ 2:0] awprot;
  logic [ 3:0] awqos;
  logic [ 3:0] awregion;
  logic        awvalid;
  logic        awready;

  // Write payload, byte enables and final beat marker.
  logic [31:0] wdata;
  logic [ 3:0] wstrb;
  logic        wlast;
  logic        wvalid;
  logic        wready;

  // Write response and completion handshake.
  logic [3:0] bid;
  logic [1:0] bresp;
  logic       bvalid;
  logic       bready;

  // Read address and burst attributes.
  logic [ 3:0] arid;
  logic [31:0] araddr;
  logic [ 7:0] arlen;
  logic [ 2:0] arsize;
  logic [ 1:0] arburst;
  logic        arlock;
  logic [ 3:0] arcache;
  logic [ 2:0] arprot;
  logic [ 3:0] arqos;
  logic [ 3:0] arregion;
  logic        arvalid;
  logic        arready;

  // Read data, status and final beat marker.
  logic [ 3:0] rid;
  logic [31:0] rdata;
  logic [ 1:0] rresp;
  logic        rlast;
  logic        rvalid;
  logic        rready;

  // GPIO pin data, direction controls and interrupt status.
  logic        irq_o;
  logic [31:0] gpio_i;
  logic [31:0] gpio_o;
  logic [31:0] gpio_oe;

  // Set idle bus values and hold reset across clock edges.
  task automatic reset_bus;
    aresetn  = 1'b0;
    awid     = 4'h0;
    awaddr   = 32'h0;
    awlen    = 8'h0;
    awsize   = AXI_BURST_SIZE_WORD;
    awburst  = AXI_BURST_TYPE_INCR;
    awlock   = 1'b0;
    awcache  = 4'h0;
    awprot   = AXI_PROTECTION_NORMAL;
    awqos    = 4'h0;
    awregion = 4'h0;
    awvalid  = 1'b0;
    wdata    = 32'h0;
    wstrb    = 4'h0;
    wlast    = 1'b0;
    wvalid   = 1'b0;
    bready   = 1'b0;
    arid     = 4'h0;
    araddr   = 32'h0;
    arlen    = 8'h0;
    arsize   = AXI_BURST_SIZE_WORD;
    arburst  = AXI_BURST_TYPE_INCR;
    arlock   = 1'b0;
    arcache  = 4'h0;
    arprot   = AXI_PROTECTION_NORMAL;
    arqos    = 4'h0;
    arregion = 4'h0;
    arvalid  = 1'b0;
    rready   = 1'b0;
    gpio_i   = 32'h0;
    repeat (2) @(negedge aclk);
    aresetn = 1'b1;
    @(negedge aclk);
  endtask

  // Issue a write using the AXI4 transfer timing.
  task automatic write_transfer(input logic [31:0] address,  // Bus address.
                                input logic [31:0] data,  // Write data.
                                input logic [3:0] strb,  // Enabled byte lanes.
                                input logic [1:0] exp_resp);  // Expected response code.
    @(negedge aclk);
    awid    = 4'h1;
    awaddr  = address;
    awlen   = 8'h0;
    awvalid = 1'b1;
    @(posedge aclk);
    while (!awready) @(posedge aclk);
    @(negedge aclk);
    awvalid = 1'b0;
    wdata   = data;
    wstrb   = strb;
    wlast   = 1'b1;
    wvalid  = 1'b1;
    @(posedge aclk);
    while (!wready) @(posedge aclk);
    @(negedge aclk);
    wvalid = 1'b0;
    wlast  = 1'b0;
    bready = 1'b1;
    @(posedge aclk);
    while (!bvalid) @(posedge aclk);
    if (bresp !== exp_resp) $fatal(1, "AXI4 GPIO write at %h got bresp=%b, expected %b", address, bresp, exp_resp);
    @(negedge aclk);
    bready = 1'b0;
  endtask

  // Check the AXI4 readback against the expected data.
  task automatic read_transfer(input logic [31:0] address,  // Bus address.
                               input logic [31:0] expected,  // Expected read data.
                               input logic [1:0] exp_resp);  // Expected response code.
    @(negedge aclk);
    arid    = 4'h2;
    araddr  = address;
    arlen   = 8'h0;
    arvalid = 1'b1;
    @(posedge aclk);
    while (!arready) @(posedge aclk);
    @(negedge aclk);
    arvalid = 1'b0;
    rready  = 1'b1;
    @(posedge aclk);
    while (!rvalid) @(posedge aclk);
    if (rresp !== exp_resp || (exp_resp == AXI_RESPONSE_OKAY && rdata !== expected))
      $fatal(
        1,
        "AXI4 GPIO read at %h returned %h (rresp=%b), expected %h (rresp=%b)",
        address,
        rdata,
        rresp,
        expected,
        exp_resp
      );
    @(negedge aclk);
    rready = 1'b0;
  endtask

  // Reset the AXI4 GPIO and execute the directed transfer checks.
  task automatic run;
    // Complete reset before starting directed accesses.
    begin : blk_bus_reset
      reset_bus();  // Drive the idle bus values during reset.
    end

    write_transfer(32'h0000_0000, 32'h0000_0000, 4'b1111, AXI_RESPONSE_OKAY);
    write_transfer(32'h0000_0004, 32'h0000_FFFF, 4'b1111, AXI_RESPONSE_OKAY);
    write_transfer(32'h0000_0008, 32'h1234_5678, 4'b1111, AXI_RESPONSE_OKAY);
    read_transfer(32'h0000_0008, 32'h1234_5678, AXI_RESPONSE_OKAY);
    write_transfer(32'h0000_0008, 32'h00AA_00BB, 4'b0101, AXI_RESPONSE_OKAY);
    read_transfer(32'h0000_0008, 32'h12AA_56BB, AXI_RESPONSE_OKAY);
    if (gpio_o !== 32'h12AA_56BB || gpio_oe !== 32'h0000_FFFF)
      $fatal(1, "AXI4 GPIO pin mismatch: gpio_o=%h gpio_oe=%h", gpio_o, gpio_oe);
    gpio_i = 32'hA5A5_5A5A;
    repeat (4) @(posedge aclk);
    read_transfer(32'h0000_000C, 32'hA5A5_5A5A, AXI_RESPONSE_OKAY);
    read_transfer(32'h0000_0400, 32'h0000_0000, AXI_RESPONSE_SLAVE_ERROR);
  endtask
endinterface
