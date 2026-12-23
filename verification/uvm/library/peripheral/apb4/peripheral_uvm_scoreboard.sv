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
//              UVM PERIPHERAL Scoreboard Class               //
//              AMBA4 APB-Lite Bus Interface                  //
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

// Check APB4 GPIO responses against the state predicted from monitored writes.
class peripheral_uvm_scoreboard extends uvm_scoreboard;
  `uvm_component_utils(peripheral_uvm_scoreboard)

  // Reference data, comparison counters and monitor connection.
  uvm_analysis_imp #(peripheral_uvm_sequence_item, peripheral_uvm_scoreboard) item_collect_export;
  logic [31:0] golden[0:8];
  int compare_cnt;
  int errors;
  int expected_cnt;

  // Pass the component identity and parent to UVM.
  function new(input string name = "scoreboard",  // UVM instance name.
               input uvm_component parent = null);  // Parent in the UVM hierarchy.
    super.new(name, parent);
    item_collect_export = new("item_collect_export", this);
    compare_cnt         = 0;
    errors              = 0;
    expected_cnt        = 17;
    for (int i = 0; i < 9; i++) golden[i] = '0;
  endfunction

  // Update the reference model or compare the observed read response.
  function void write(
    /* Observed transfer. */ peripheral_uvm_sequence_item tr);
    // Keep comparison data local to the current transaction.
    begin
      // Observed transaction and comparison state.
      string       msg;
      bit          oob;
      logic  [3:0] idx;
      oob = (tr.addr > 32'd8);
      idx = tr.addr[3:0];
      if (tr.err !== 1'b0) begin
        msg = $sformatf("APB4 GPIO unexpected pslverr at %h", tr.addr);
        errors++;
        `uvm_error("SCOREBOARD", msg);
      end else if (tr.is_write) begin
        if (!oob) begin
          for (int b = 0; b < 4; b++) begin
            if (tr.strb[b]) golden[idx][8*b+:8] = tr.wdata[8*b+:8];
          end
        end
      end else begin
        // Predicted data for the current read.
        logic [31:0] exp_d;
        exp_d = oob ? 32'h0 : golden[idx];
        if (tr.rdata !== exp_d) begin
          msg = $sformatf("APB4 GPIO read mismatch at %h: got %h expected %h", tr.addr, tr.rdata, exp_d);
          errors++;
          `uvm_error("SCOREBOARD", msg);
        end
      end
      compare_cnt++;
    end
  endfunction

  // Check the final comparison count and reject mismatches.
  function void check_phase(
    /* Current UVM phase. */ uvm_phase phase);
    super.check_phase(phase);
    if (errors != 0 || compare_cnt != expected_cnt)
      `uvm_fatal(get_type_name(), $sformatf(
                 "UVM APB4 GPIO check failed: compared=%0d expected=%0d errors=%0d", compare_cnt, expected_cnt, errors))
  endfunction

  // Report the number of transfers checked.
  function void report_phase(
    /* Current UVM phase. */ uvm_phase phase);
    super.report_phase(phase);
    $display("Peripheral uvm APB4 GPIO PASS (%0d transactions)", compare_cnt);
  endfunction
endclass
