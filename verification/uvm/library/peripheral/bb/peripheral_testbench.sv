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

`include "uvm_macros.svh"
import uvm_pkg::*;

`include "peripheral_model.sv"

// Connect the Backbone GPIO to the test interface and simulation clock.
module peripheral_uvm_tb;

  // The two-state clock starts low.
  bit mclk;

  // Toggle every five simulation time units for a ten-unit clock period.
  always begin : p_bus_clock
    #5 mclk = ~mclk;
  end

  // Distribute the generated clock to the shared bus interface.
  peripheral_design_if u_bus (mclk);

  // Connect the Backbone GPIO to the test signals.
  peripheral_design u_design (
    .mclk      (u_bus.mclk),
    .puc_rst   (u_bus.puc_rst),
    .per_addr  (u_bus.per_addr),
    .per_din   (u_bus.per_din),
    .per_en    (u_bus.per_en),
    .per_we    (u_bus.per_we),
    .per_dout  (u_bus.per_dout),
    .p1_din    (u_bus.p1_din),
    .p2_din    (u_bus.p2_din),
    .p3_din    (u_bus.p3_din),
    .p4_din    (u_bus.p4_din),
    .p5_din    (u_bus.p5_din),
    .p6_din    (u_bus.p6_din),
    .p1_dout   (u_bus.p1_dout),
    .p1_dout_en(u_bus.p1_dout_en),
    .p1_sel    (u_bus.p1_sel),
    .p2_dout   (u_bus.p2_dout),
    .p2_dout_en(u_bus.p2_dout_en),
    .p2_sel    (u_bus.p2_sel),
    .p3_dout   (u_bus.p3_dout),
    .p3_dout_en(u_bus.p3_dout_en),
    .p3_sel    (u_bus.p3_sel),
    .p4_dout   (u_bus.p4_dout),
    .p4_dout_en(u_bus.p4_dout_en),
    .p4_sel    (u_bus.p4_sel),
    .p5_dout   (u_bus.p5_dout),
    .p5_dout_en(u_bus.p5_dout_en),
    .p5_sel    (u_bus.p5_sel),
    .p6_dout   (u_bus.p6_dout),
    .p6_dout_en(u_bus.p6_dout_en),
    .p6_sel    (u_bus.p6_sel),
    .p1dir     (u_bus.p1dir),
    .p1ifg     (u_bus.p1ifg),
    .irq_port1 (u_bus.irq_port1),
    .irq_port2 (u_bus.irq_port2)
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
