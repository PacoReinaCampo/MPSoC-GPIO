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
//              UVM PERIPHERAL Sequence Class                 //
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

// Send write and read transactions to the Wishbone sequencer.
class peripheral_uvm_sequence extends uvm_sequence #(peripheral_uvm_sequence_item);
  `uvm_object_utils(peripheral_uvm_sequence)

  // Number of write and read pairs to generate.
  int count;

  // Initialize the UVM object with its instance name.
  function new(
    /* UVM instance name. */ string name = "peripheral_uvm_sequence");
    super.new(name);
    count = 8;
  endfunction

  // Send paired accesses and complete the sequence with a boundary case.
  task body();
    // Sequence items and stimulus data for write and read pairs.
    peripheral_uvm_sequence_item       tr;
    logic                        [7:0] rw_addrs[0:4] = '{8'h04, 8'h08, 8'h0C, 8'h10, 8'h14};
    logic                        [7:0] target;

    for (int i = 0; i < count; i++) begin
      target = rw_addrs[i%5];
      tr     = peripheral_uvm_sequence_item::type_id::create($sformatf("wr_%0d", i));
      start_item(tr);
      tr.is_write = 1'b1;
      tr.addr     = target;
      tr.strb     = 4'b1111;
      tr.wdata    = 32'h1357_2468 ^ (32'(i) * 32'h0101_0101);
      finish_item(tr);

      tr = peripheral_uvm_sequence_item::type_id::create($sformatf("rd_%0d", i));
      start_item(tr);
      tr.is_write = 1'b0;
      tr.addr     = target;
      tr.strb     = 4'b1111;
      tr.wdata    = '0;
      finish_item(tr);
    end

    tr = peripheral_uvm_sequence_item::type_id::create("corner_tr");
    start_item(tr);
    tr.is_write = 1'b0;
    tr.addr     = 8'h04;
    tr.strb     = 4'b0001;
    tr.wdata    = '0;
    finish_item(tr);
  endtask
endclass
