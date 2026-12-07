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

module peripheral_uvm_testbench;
  bit mclk;
  always #5 mclk = ~mclk;

  peripheral_design_if vif (mclk);

  peripheral_design dut (
    .mclk       (vif.mclk),
    .puc_rst    (vif.puc_rst),
    .per_addr   (vif.per_addr),
    .per_din    (vif.per_din),
    .per_en     (vif.per_en),
    .per_we     (vif.per_we),
    .per_dout   (vif.per_dout),
    .p1_din     (vif.p1_din),
    .p2_din     (vif.p2_din),
    .p3_din     (vif.p3_din),
    .p4_din     (vif.p4_din),
    .p5_din     (vif.p5_din),
    .p6_din     (vif.p6_din),
    .p1_dout    (vif.p1_dout),
    .p1_dout_en (vif.p1_dout_en),
    .p1_sel     (vif.p1_sel),
    .p2_dout    (vif.p2_dout),
    .p2_dout_en (vif.p2_dout_en),
    .p2_sel     (vif.p2_sel),
    .p3_dout    (vif.p3_dout),
    .p3_dout_en (vif.p3_dout_en),
    .p3_sel     (vif.p3_sel),
    .p4_dout    (vif.p4_dout),
    .p4_dout_en (vif.p4_dout_en),
    .p4_sel     (vif.p4_sel),
    .p5_dout    (vif.p5_dout),
    .p5_dout_en (vif.p5_dout_en),
    .p5_sel     (vif.p5_sel),
    .p6_dout    (vif.p6_dout),
    .p6_dout_en (vif.p6_dout_en),
    .p6_sel     (vif.p6_sel),
    .p1dir      (vif.p1dir),
    .p1ifg      (vif.p1ifg),
    .irq_port1  (vif.irq_port1),
    .irq_port2  (vif.irq_port2)
  );

  initial begin
    uvm_config_db#(virtual peripheral_design_if)::set(uvm_root::get(), "*", "vif", vif);
    $dumpfile("dump.vcd");
    $dumpvars(0, peripheral_uvm_testbench);
    run_test("peripheral_uvm_test");
  end
endmodule
