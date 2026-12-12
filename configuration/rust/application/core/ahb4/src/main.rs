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

use core_library_ahb4::code::peripheral_design::*;

fn main() {
    let mut invalid = Config::default();
    invalid.base_addr |= 1;
    assert!(Model::new(invalid).is_err());

    let config = Config::default();
    let mut model = Model::new(config).expect("valid configuration");

    let mut idle = Input::default();
    let mut value: u32;
    assert_eq!(model.cycle(), 0);
    idle.reset = true;
    model.tick(idle);
    idle.reset = false;
    assert_eq!(model.cycle(), 1);
    value = 3;
    assert_eq!(model.write(GPIO_MODE, 4, value), STATUS_OK);
    value = 7;
    assert_eq!(model.write(GPIO_DIRECTION, 4, value), STATUS_OK);
    assert_eq!(model.write(GPIO_OUTPUT, 4, value), STATUS_OK);
    let out = model.tick(idle);
    assert!(out.gpio_out == 4 && out.gpio_enable == 4);
    value = 1;
    assert_eq!(model.write(GPIO_TR_TYPE, 4, value), STATUS_OK);
    assert_eq!(model.write(GPIO_TR_LVL1, 4, value), STATUS_OK);
    assert_eq!(model.write(GPIO_IRQ_ENA, 4, value), STATUS_OK);
    idle.gpio_in = 1;
    for _ in 0..3 {
        model.tick(idle);
    }
    assert!(model.tick(idle).irq);
    assert_eq!(model.write(GPIO_TR_STAT, 4, value), STATUS_OK);
    assert!(!model.tick(idle).irq);
    println!("GPIO / AHB4 passed");
}
