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
//              UVM PERIPHERAL Environment Class              //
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

// Route Wishbone monitor observations to the scoreboard.
class peripheral_uvm_environment extends uvm_env;
  `uvm_component_utils(peripheral_uvm_environment)

  // Stimulus and checking components for this test.
  peripheral_uvm_agent      agent;
  peripheral_uvm_scoreboard scoreboard;

  // Pass the component identity and parent to UVM.
  function new(input string name = "environment",  // UVM instance name.
               input uvm_component parent = null);  // Parent in the UVM hierarchy.
    super.new(name, parent);
  endfunction

  // Build the test hierarchy through the UVM factory.
  function void build_phase(
    /* Current UVM phase. */ uvm_phase phase);
    super.build_phase(phase);
    agent      = peripheral_uvm_agent::type_id::create("agent", this);
    scoreboard = peripheral_uvm_scoreboard::type_id::create("scoreboard", this);
  endfunction

  // Forward monitored transactions to the scoreboard.
  function void connect_phase(
    /* Current UVM phase. */ uvm_phase phase);
    super.connect_phase(phase);
    agent.monitor.item_collect_port.connect(scoreboard.item_collect_export);
  endfunction
endclass
