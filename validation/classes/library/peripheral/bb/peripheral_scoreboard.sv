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
//              Classes PERIPHERAL Scoreboard Class           //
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

// Check Backbone GPIO responses against the state predicted from monitored writes.
class peripheral_scoreboard;

  // Reference data, comparison counters and monitor connection.
  mailbox #(peripheral_transaction) monitor_to_scoreboard;
  logic [15:0] golden[0:63];
  int compare_cnt;
  int errors;

  // Initialize the reference model and connect the observation mailbox.
  function new(
    /* Transactions for checking. */ mailbox#(peripheral_transaction) monitor_to_scoreboard);
    this.monitor_to_scoreboard = monitor_to_scoreboard;
    this.compare_cnt           = 0;
    this.errors                = 0;
    for (int i = 0; i < 64; i++) golden[i] = '0;
  endfunction

  // Consume monitor observations in order and track comparison errors.
  task run();
    // Observed transaction and comparison state.
    peripheral_transaction tr;
    string                 msg;
    forever begin
      monitor_to_scoreboard.get(tr);
      // Keep comparison data local to the current transaction.
      begin
        // Resolve the target register or memory address.
        bit         valid_a;
        logic [5:0] idx;
        valid_a = (tr.addr == 14'h0011 || tr.addr == 14'h0012 || tr.addr == 14'h000D || tr.addr == 14'h000F ||
                   tr.addr == 14'h0019 || tr.addr == 14'h001B);
        idx = tr.addr[5:0];
        if (tr.is_write) begin
          if (valid_a) begin
            if (tr.strb[0]) golden[idx][7:0] = tr.wdata[7:0];
            if (tr.strb[1]) golden[idx][15:8] = tr.wdata[15:8];
          end
        end else begin
          // Predicted data for the current read.
          logic [15:0] exp_d;
          exp_d = valid_a ? golden[idx] : 16'h0000;
          if (tr.rdata !== exp_d) begin
            msg = $sformatf("BB GPIO read mismatch at %h: got %h expected %h", tr.addr, tr.rdata, exp_d);
            errors++;
            $error("%s", msg);
          end
        end
        compare_cnt++;
      end
    end
  endtask
endclass
