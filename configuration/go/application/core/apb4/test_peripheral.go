// Copyright (c) 2020-2024 by the author(s)                                      //
//                                                                               //
// Permission is hereby granted, free of charge, to any person obtaining a copy  //
// of this software and associated documentation files (the "Software"), to deal //
// in the Software without restriction, including without limitation the rights  //
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     //
// copies of the Software, and to permit persons to whom the Software is         //
// furnished to do so, subject to the following conditions:                      //
//                                                                               //
// The above copyright notice and this permission notice shall be included in    //
// all copies or substantial portions of the Software.                           //
//                                                                               //
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    //
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      //
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   //
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        //
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, //
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     //
// THE SOFTWARE.                                                                 //
//                                                                               //
// ============================================================================= //
// Author(s):                                                                    //
//   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           //
//                                                                               //
///////////////////////////////////////////////////////////////////////////////////

package main

import (
	"fmt"
	bus "go/library/core/apb4"
	"os"
	"runtime"
)

func check(ok bool) {
	if !ok {
		_, _, line, _ := runtime.Caller(1)
		fmt.Fprintf(os.Stderr, "GPIO / APB4 failed at line %d\n", line)
		os.Exit(1)
	}
}

func main() {
	invalid := bus.DefaultConfig()
	invalid.BaseAddr |= 1
	_, invalidErr := bus.New(invalid)
	check(invalidErr != nil)
	config := bus.DefaultConfig()
	model, err := bus.New(config)
	check(err == nil)
	idle := bus.Input{}
	var value uint32
	check(model.Cycle() == 0)
	idle.Reset = true
	model.Tick(idle)
	idle.Reset = false
	check(model.Cycle() == 1)
	value = 3
	check(uint32(model.Write(bus.GPIOMode, 4, value)) == bus.StatusOK)
	value = 7
	check(uint32(model.Write(bus.GPIODirection, 4, value)) == bus.StatusOK)
	check(uint32(model.Write(bus.GPIOOutput, 4, value)) == bus.StatusOK)
	out := model.Tick(idle)
	check(out.GPIOOut == 4 && out.GPIOEnable == 4)
	value = 1
	check(uint32(model.Write(bus.GPIOTrType, 4, value)) == bus.StatusOK)
	check(uint32(model.Write(bus.GPIOTrLvl1, 4, value)) == bus.StatusOK)
	check(uint32(model.Write(bus.GPIOIRQEna, 4, value)) == bus.StatusOK)
	idle.GPIOIn = 1
	for i := uint32(0); i < 3; i++ {
		model.Tick(idle)
	}
	check(model.Tick(idle).IRQ)
	check(uint32(model.Write(bus.GPIOTrStat, 4, value)) == bus.StatusOK)
	check(!model.Tick(idle).IRQ)
	fmt.Println("GPIO / APB4 passed")
}
