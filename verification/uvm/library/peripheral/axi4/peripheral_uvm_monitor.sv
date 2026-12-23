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
//              UVM PERIPHERAL Monitor Class                  //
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

// Capture AXI4 transfers and forward observations to the scoreboard.
class peripheral_uvm_monitor extends uvm_monitor;
  `uvm_component_utils(peripheral_uvm_monitor)

  // Observed interface and destination for sampled transfers.
  virtual peripheral_design_if vif;
  uvm_analysis_port #(peripheral_uvm_sequence_item) item_collect_port;

  // Pass the component identity and parent to UVM.
  function new(input string name = "monitor",  // UVM instance name.
               input uvm_component parent = null);  // Parent in the UVM hierarchy.
    super.new(name, parent);
    item_collect_port = new("item_collect_port", this);
  endfunction

  // Retrieve the virtual interface from the test configuration.
  function void build_phase(
    /* Current UVM phase. */ uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual peripheral_design_if)::get(this, "", "vif", vif))
      `uvm_fatal(get_type_name(), "Virtual interface not set")
  endfunction

  // Publish observed bus activity for independent checking.
  task run_phase(
    /* Current UVM phase. */ uvm_phase phase);
    // Capture the transfer fields needed to reconstruct a transaction.
    peripheral_uvm_sequence_item tr;
    forever begin
      @(posedge vif.aclk);
      if (vif.aresetn && vif.awvalid && vif.awready) begin
        tr          = peripheral_uvm_sequence_item::type_id::create("tr");
        tr.is_write = 1'b1;
        tr.addr     = vif.awaddr;
        do @(posedge vif.aclk); while (!(vif.wvalid && vif.wready));
        tr.wdata = vif.wdata;
        tr.strb  = vif.wstrb;
        do @(posedge vif.aclk); while (!(vif.bvalid && vif.bready));
        tr.rdata = 32'h0;
        tr.err   = (vif.bresp != AXI_RESPONSE_OKAY);
        item_collect_port.write(tr);
      end else if (vif.aresetn && vif.arvalid && vif.arready) begin
        tr          = peripheral_uvm_sequence_item::type_id::create("tr");
        tr.is_write = 1'b0;
        tr.addr     = vif.araddr;
        tr.strb     = 4'b0000;
        tr.wdata    = 32'h0;
        do @(posedge vif.aclk); while (!(vif.rvalid && vif.rready));
        tr.rdata = vif.rdata;
        tr.err   = (vif.rresp != AXI_RESPONSE_OKAY);
        item_collect_port.write(tr);
      end
    end
  endtask
endclass
