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
//              MPSoC-NoC Verification Template                               //
//              Tasks BFM Testbench                                           //
//              openMSP430 BackBone Bus Interface                             //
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

`include "peripheral_model.sv"

import peripheral_bb_pkg::*;

// Connect the Backbone slave model to the test interface and simulation clock.
module peripheral_tb;

  // The two-state clock starts low.
  bit mclk;

  // Toggle every five simulation time units for a ten-unit clock period.
  always begin : p_bus_clock
    #5 mclk = ~mclk;
  end

  // Distribute the generated clock to the shared bus interface.
  peripheral_design_if u_bus (mclk);

  // Connect the Backbone slave model to the test signals.
  peripheral_design #(
    .BASE_ADDR(BB_BASE_ADDR)
  ) u_design (
    .per_dout(u_bus.per_dout),
    .mclk    (u_bus.mclk),
    .per_addr(u_bus.per_addr),
    .per_din (u_bus.per_din),
    .per_en  (u_bus.per_en),
    .per_we  (u_bus.per_we),
    .puc_rst (u_bus.puc_rst)
  );

  // Record the bus trace and execute the interface stimulus.
  initial begin : p_directed_test
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_tb);
    u_bus.run();
    $display("Peripheral tasks BB template PASS");
    $finish;
  end
endmodule
