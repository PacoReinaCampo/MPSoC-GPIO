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

#include "../../../library/core/axi4/peripheral_design.h"

#include <stdio.h>
#include <stdlib.h>

#define CHECK(expression)                                                                          \
    do {                                                                                           \
        if (!(expression)) {                                                                       \
            fprintf(stderr, "%s:%d: %s\n", "GPIO / AXI4", __LINE__, #expression);                  \
            peripheral_destroy(model);                                                             \
            return EXIT_FAILURE;                                                                   \
        }                                                                                          \
    } while (0)

int main(void)
{
    peripheral_config config = peripheral_defaults();
    peripheral_design *model = peripheral_create(&config);
    peripheral_input idle = {0};
    uint32_t value;
    CHECK(model != NULL);
    CHECK(peripheral_cycle(model) == 0);
    idle.reset = true;
    peripheral_tick(model, idle);
    idle.reset = false;
    CHECK(peripheral_cycle(model) == 1);

    value = 3;
    CHECK(peripheral_transfer(model, true, GPIO_MODE, 4, &value) == PERIPHERAL_OK);
    value = 7;
    CHECK(peripheral_transfer(model, true, GPIO_DIRECTION, 4, &value) == PERIPHERAL_OK);
    CHECK(peripheral_transfer(model, true, GPIO_OUTPUT, 4, &value) == PERIPHERAL_OK);
    peripheral_output out = peripheral_tick(model, idle);
    CHECK(out.gpio_o == 4 && out.gpio_oe == 4);
    value = 1;
    CHECK(peripheral_transfer(model, true, GPIO_TR_TYPE, 4, &value) == PERIPHERAL_OK);
    CHECK(peripheral_transfer(model, true, GPIO_TR_LVL1, 4, &value) == PERIPHERAL_OK);
    CHECK(peripheral_transfer(model, true, GPIO_IRQ_ENA, 4, &value) == PERIPHERAL_OK);
    idle.gpio_i = 1;
    for (unsigned i = 0; i < 3; ++i)
        peripheral_tick(model, idle);
    CHECK(peripheral_tick(model, idle).irq_o);
    CHECK(peripheral_transfer(model, true, GPIO_TR_STAT, 4, &value) == PERIPHERAL_OK);
    CHECK(!peripheral_tick(model, idle).irq_o);

    peripheral_destroy(model);
    puts("GPIO / AXI4 passed");
    return EXIT_SUCCESS;
}
