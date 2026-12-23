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
//              UVM PERIPHERAL GPIO Testbench                 //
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

`include "uvm_macros.svh"
import uvm_pkg::*;

`include "peripheral_model.sv"

// Connect the AHB-Lite GPIO to the test interface and simulation clock.
module peripheral_uvm_tb;

  // The two-state clock starts low.
  bit hclk;

  // Toggle every five simulation time units for a ten-unit clock period.
  always begin : p_bus_clock
    #5 hclk = ~hclk;
  end

  // Distribute the generated clock to the shared bus interface.
  peripheral_design_if u_bus (hclk);

  // Connect the AHB-Lite GPIO to the test signals.
  peripheral_design u_design (
    .hclk     (u_bus.hclk),
    .hresetn  (u_bus.hresetn),
    .hsel     (u_bus.hsel),
    .haddr    (u_bus.haddr),
    .htrans   (u_bus.htrans),
    .hwrite   (u_bus.hwrite),
    .hsize    (u_bus.hsize),
    .hburst   (u_bus.hburst),
    .hprot    (u_bus.hprot),
    .hmastlock(u_bus.hmastlock),
    .hwdata   (u_bus.hwdata),
    .hready   (u_bus.hready),
    .hreadyout(u_bus.hreadyout),
    .hresp    (u_bus.hresp),
    .hrdata   (u_bus.hrdata),
    .irq_o    (u_bus.irq_o),
    .gpio_i   (u_bus.gpio_i),
    .gpio_o   (u_bus.gpio_o),
    .gpio_oe  (u_bus.gpio_oe)
  );

  // Publish the bus interface before UVM builds the test hierarchy.
  initial begin : p_uvm_test
    // Publish the concrete interface instance under the key used by the driver and monitor.
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", u_bus);
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_uvm_tb);
    run_test("peripheral_uvm_test");
  end
endmodule
