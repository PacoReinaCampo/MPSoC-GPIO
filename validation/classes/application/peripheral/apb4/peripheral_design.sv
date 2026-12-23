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
//              Classes PERIPHERAL GPIO Design Wrapper        //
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

import peripheral_apb4_pkg::*;

// Expose the APB4 GPIO signals to the testbench.
module peripheral_design (
  // Clock and reset for bus transfers.
  input  logic                    pclk,
  input  logic                    presetn,
  // APB4 request and response signals.
  input  logic                    psel,
  input  logic                    penable,
  input  logic [PADDR_SIZE  -1:0] paddr,
  input  logic                    pwrite,
  input  logic [PSTRB_SIZE  -1:0] pstrb,
  input  logic [PDATA_SIZE  -1:0] pwdata,
  output logic [PDATA_SIZE  -1:0] prdata,
  output logic                    pready,
  output logic                    pslverr,
  // GPIO pin data, direction controls and interrupt status.
  output logic                    irq_o,
  input  logic [PDATA_SIZE  -1:0] gpio_i,
  output logic [PDATA_SIZE  -1:0] gpio_o,
  output logic [PDATA_SIZE  -1:0] gpio_oe
);

  // Pass the testbench bus and GPIO pins through to the peripheral.
  peripheral_gpio_apb4 #(
    .PDATA_SIZE(PDATA_SIZE),
    .PADDR_SIZE(PADDR_SIZE)
  ) u_dut (
    .presetn(presetn),
    .pclk   (pclk),
    .psel   (psel),
    .penable(penable),
    .paddr  (paddr),
    .pwrite (pwrite),
    .pstrb  (pstrb),
    .pwdata (pwdata),
    .prdata (prdata),
    .pready (pready),
    .pslverr(pslverr),
    .irq_o  (irq_o),
    .gpio_i (gpio_i),
    .gpio_o (gpio_o),
    .gpio_oe(gpio_oe)
  );
endmodule
