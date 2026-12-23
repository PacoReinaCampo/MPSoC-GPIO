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
//              Tasks PERIPHERAL GPIO Testbench               //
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

`include "peripheral_model.sv"

import peripheral_ahb4_pkg::*;

// Connect the AHB-Lite GPIO to the test interface and simulation clock.
module peripheral_tb;

  // The two-state clock starts low.
  bit hclk;

  // Toggle every five simulation time units for a ten-unit clock period.
  always begin : p_bus_clock
    #5 hclk = ~hclk;
  end

  // Distribute the generated clock to the shared bus interface.
  peripheral_design_if u_interface (hclk);

  // Connect the AHB-Lite GPIO to the test signals.
  peripheral_design u_design (
    .hclk     (u_interface.hclk),
    .hresetn  (u_interface.hresetn),
    .hsel     (u_interface.hsel),
    .haddr    (u_interface.haddr),
    .htrans   (u_interface.htrans),
    .hwrite   (u_interface.hwrite),
    .hsize    (u_interface.hsize),
    .hburst   (u_interface.hburst),
    .hprot    (u_interface.hprot),
    .hmastlock(u_interface.hmastlock),
    .hwdata   (u_interface.hwdata),
    .hready   (u_interface.hready),
    .hreadyout(u_interface.hreadyout),
    .hresp    (u_interface.hresp),
    .hrdata   (u_interface.hrdata),
    .irq_o    (u_interface.irq_o),
    .gpio_i   (u_interface.gpio_i),
    .gpio_o   (u_interface.gpio_o),
    .gpio_oe  (u_interface.gpio_oe)
  );

  // Record the bus trace and execute the interface stimulus.
  initial begin : p_directed_test
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_tb);
    u_interface.run();
    $display("Peripheral tasks AHB4 GPIO PASS");
    $finish;
  end
endmodule
