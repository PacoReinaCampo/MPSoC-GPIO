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

`include "uvm_macros.svh"
import uvm_pkg::*;

`include "peripheral_model.sv"

// Connect the AXI4 GPIO to the test interface and simulation clock.
module peripheral_uvm_tb;

  // The two-state clock starts low.
  bit aclk;

  // Toggle every five simulation time units for a ten-unit clock period.
  always begin : p_bus_clock
    #5 aclk = ~aclk;
  end

  // Distribute the generated clock to the shared bus interface.
  peripheral_design_if u_bus (aclk);

  // Connect the AXI4 GPIO to the test signals.
  peripheral_design u_design (
    .aclk    (u_bus.aclk),
    .aresetn (u_bus.aresetn),
    .awid    (u_bus.awid),
    .awaddr  (u_bus.awaddr),
    .awlen   (u_bus.awlen),
    .awsize  (u_bus.awsize),
    .awburst (u_bus.awburst),
    .awlock  (u_bus.awlock),
    .awcache (u_bus.awcache),
    .awprot  (u_bus.awprot),
    .awqos   (u_bus.awqos),
    .awregion(u_bus.awregion),
    .awvalid (u_bus.awvalid),
    .awready (u_bus.awready),
    .wdata   (u_bus.wdata),
    .wstrb   (u_bus.wstrb),
    .wlast   (u_bus.wlast),
    .wvalid  (u_bus.wvalid),
    .wready  (u_bus.wready),
    .bid     (u_bus.bid),
    .bresp   (u_bus.bresp),
    .bvalid  (u_bus.bvalid),
    .bready  (u_bus.bready),
    .arid    (u_bus.arid),
    .araddr  (u_bus.araddr),
    .arlen   (u_bus.arlen),
    .arsize  (u_bus.arsize),
    .arburst (u_bus.arburst),
    .arlock  (u_bus.arlock),
    .arcache (u_bus.arcache),
    .arprot  (u_bus.arprot),
    .arqos   (u_bus.arqos),
    .arregion(u_bus.arregion),
    .arvalid (u_bus.arvalid),
    .arready (u_bus.arready),
    .rid     (u_bus.rid),
    .rdata   (u_bus.rdata),
    .rresp   (u_bus.rresp),
    .rlast   (u_bus.rlast),
    .rvalid  (u_bus.rvalid),
    .rready  (u_bus.rready),
    .irq_o   (u_bus.irq_o),
    .gpio_i  (u_bus.gpio_i),
    .gpio_o  (u_bus.gpio_o),
    .gpio_oe (u_bus.gpio_oe)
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
