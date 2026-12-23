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
//              Classes PERIPHERAL Monitor Class              //
//              TileLink TL-UL Bus Interface                  //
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

// Capture TileLink transfers and forward observations to the scoreboard.
class peripheral_monitor;

  // Observed interface and destination for sampled transfers.
  virtual peripheral_design_if vif;
  mailbox #(peripheral_transaction) monitor_to_scoreboard;

  // Bind the sampled interface and observation mailbox.
  function new(input mailbox#(peripheral_transaction) monitor_to_scoreboard,  // Transactions for checking.
               input virtual peripheral_design_if vif);  // Shared bus interface.
    this.monitor_to_scoreboard = monitor_to_scoreboard;
    this.vif                   = vif;
  endfunction

  // Publish observed bus activity for independent checking.
  task run();
    // Capture the transfer fields needed to reconstruct a transaction.
    peripheral_transaction tr;
    forever begin
      @(posedge vif.clk);
      if (vif.rst_n && vif.a_valid && vif.a_ready) begin
        tr          = new();
        tr.addr     = vif.a_address;
        tr.is_write = (vif.a_opcode == OPCODE_TL_A_PUT_FULL_DATA || vif.a_opcode == OPCODE_TL_A_PUT_PARTIAL_DATA);
        tr.strb     = vif.a_mask;
        tr.wdata    = vif.a_data;
        do @(posedge vif.clk); while (!(vif.d_valid && vif.d_ready));
        tr.rdata = vif.d_data;
        tr.err   = vif.d_denied;
        monitor_to_scoreboard.put(tr);
      end
    end
  endtask
endclass
