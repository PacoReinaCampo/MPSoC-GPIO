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

#ifndef MPSOC_GPIO_AXI4_PERIPHERAL_DESIGN_H
#define MPSOC_GPIO_AXI4_PERIPHERAL_DESIGN_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    PERIPHERAL_OK = 0,
    PERIPHERAL_ACCESS_ERROR = 2,
    PERIPHERAL_DECODE_ERROR = 3,
    PERIPHERAL_TIMEOUT = 4
} peripheral_status;

/* Options supplied when allocating an independent model instance. */
typedef struct {
    uint32_t base_addr;
    unsigned wait_states, id_width, timeout;
    bool word_addressed;
    unsigned gpio_width;
} peripheral_config;

typedef struct peripheral_design peripheral_design;

/* GPIO byte offsets. TR_STAT is write-one-to-clear. */
enum peripheral_register {
    GPIO_MODE = 0,
    GPIO_DIRECTION = 4,
    GPIO_OUTPUT = 8,
    GPIO_INPUT = 12,
    GPIO_TR_TYPE = 16,
    GPIO_TR_LVL0 = 20,
    GPIO_TR_LVL1 = 24,
    GPIO_TR_STAT = 28,
    GPIO_IRQ_ENA = 32
};

/* AXI4 accepts independent AW, W and AR handshakes and retains stalled responses. */
typedef struct {
    bool reset, awvalid, awlock, wvalid, wlast, bready, arvalid, arlock, rready;
    uint32_t awaddr, araddr, wdata;
    unsigned awid, awlen, awsize, awburst, wstrb, arid, arlen, arsize, arburst;
    uint32_t gpio_i;

} peripheral_input;
typedef struct {
    bool awready, wready, bvalid, arready, rvalid, rlast;
    uint32_t rdata;
    unsigned bid, bresp, rid, rresp;

    uint32_t gpio_o, gpio_oe;
    bool irq_o;
} peripheral_output;

/* Create a zero-initialized model from validated options. NULL selects defaults. */
peripheral_config peripheral_defaults(void);
peripheral_design *peripheral_create(const peripheral_config *config);
void peripheral_destroy(peripheral_design *model);

/* Return outputs sampled on this cycle and then advance model state. */
peripheral_output peripheral_tick(peripheral_design *model, peripheral_input input);

/* Perform a blocking 1-, 2- or 4-byte bus access with right-justified data. */
peripheral_status peripheral_transfer(peripheral_design *model, bool write, uint32_t offset,
                                      unsigned bytes, uint32_t *value);

/* Inspect a full MMIO word without side effects or advancing the model. */
peripheral_status peripheral_peek(peripheral_design *model, uint32_t address, uint32_t *value);
uint64_t peripheral_cycle(const peripheral_design *model);

#ifdef __cplusplus
}
#endif
#endif /* MPSOC_GPIO_AXI4_PERIPHERAL_DESIGN_H */
