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
//              Classes PERIPHERAL Generator Class            //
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

// Queue Backbone write and read transactions for the driver.
class peripheral_generator;

  // Request queue and number of write and read pairs.
  mailbox #(peripheral_transaction) generator_to_driver;
  int count;

  // Connect the generator to the request mailbox.
  function new(
    /* Requests for the driver. */ mailbox#(peripheral_transaction) generator_to_driver);
    this.generator_to_driver = generator_to_driver;
    this.count               = 8;
  endfunction

  // Issue write and read pairs, followed by a boundary case.
  task run();
    // Transaction handles and stimulus data for write and read pairs.
    peripheral_transaction        tr;
    logic                  [13:0] rw_addrs[0:5] = '{14'h0011, 14'h0012, 14'h000D, 14'h000F, 14'h0019, 14'h001B};
    logic                  [13:0] target;

    for (int i = 0; i < count; i++) begin
      target      = rw_addrs[i%6];
      tr          = new();
      tr.is_write = 1'b1;
      tr.addr     = target;
      tr.strb     = (i % 3 == 0) ? 2'b11 : ((i % 3 == 1) ? 2'b01 : 2'b10);
      tr.wdata    = 16'h1357_2468 ^ (16'(i) * 16'h0101_0101);
      generator_to_driver.put(tr);

      tr          = new();
      tr.is_write = 1'b0;
      tr.addr     = target;
      tr.strb     = 2'b11;
      tr.wdata    = '0;
      generator_to_driver.put(tr);
    end

    // Corner / error / out-of-range transaction
    tr          = new();
    tr.is_write = 1'b0;
    tr.addr     = 14'h0000;
    tr.strb     = 2'b00;
    tr.wdata    = '0;
    generator_to_driver.put(tr);
  endtask
endclass
