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

#include "peripheral_design.h"

#include <stdlib.h>
#include <string.h>

typedef struct {

    bool valid, denied, get;
    uint32_t data;
    unsigned size, source;
} bus_state;

typedef struct {
    uint32_t regs[9];
    uint32_t sync_first, previous, events, pin_mask;
} core_state;

struct peripheral_design {
    peripheral_config config;
    core_state core;
    bus_state *ports;
    uint64_t cycle;
    uint64_t window;
};

/* Expand four byte enables to the corresponding little-endian data lanes. */
static uint32_t byte_mask(unsigned strobe)
{
    uint32_t mask = 0;
    for (unsigned lane = 0; lane < 4; ++lane) {
        if (strobe & (1u << lane))
            mask |= UINT32_C(0xff) << (8 * lane);
    }
    return mask;
}

/* Convert a naturally aligned size code into a nonzero byte-lane mask. */
static unsigned lanes(uint64_t address, unsigned size)
{
    if (size > 2 || address > UINT32_MAX)
        return 0;
    unsigned bytes = 1u << size;
    if (address & (bytes - 1))
        return 0;
    return ((1u << bytes) - 1) << (address & 3);
}

static bool in_window(const peripheral_design *m, uint32_t address);
static peripheral_status drive_transfer(peripheral_design *m, bool write, uint32_t address,
                                        unsigned size, unsigned mask, uint32_t *value);
static peripheral_status read_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                   bool commit, uint32_t *value);
static peripheral_status write_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                    uint32_t data);

static bool core_init(peripheral_design *m)
{
    m->window = 36;
    return m->config.gpio_width >= 1 && m->config.gpio_width <= 32;
}

static void core_destroy(peripheral_design *m)
{
    (void)m;
}

static void core_reset(peripheral_design *m)
{
    memset(&m->core, 0, sizeof(m->core));
    m->core.pin_mask = UINT32_MAX >> (32 - m->config.gpio_width);
}

static peripheral_status core_read(peripheral_design *m, uint32_t offset, unsigned strobe,
                                   bool commit, uint32_t *value)
{
    (void)strobe;
    (void)commit;
    *value = m->core.regs[offset / 4];
    return PERIPHERAL_OK;
}

static peripheral_status core_write(peripheral_design *m, uint32_t offset, unsigned strobe,
                                    uint32_t data)
{
    uint32_t mask = byte_mask(strobe);
    uint32_t *reg = &m->core.regs[offset / 4];
    if (!mask)
        return PERIPHERAL_OK;
    if (offset == GPIO_INPUT)
        return PERIPHERAL_ACCESS_ERROR;
    if (offset == GPIO_TR_STAT)
        *reg &= ~(data & mask);
    else
        *reg = ((*reg & ~mask) | (data & mask)) & m->core.pin_mask;
    return PERIPHERAL_OK;
}

/* Sample open-drain outputs and edge/level triggers before MMIO updates. */
static void core_before(peripheral_design *m, const peripheral_input *i, peripheral_output *o)
{
    (void)i;
    core_state *c = &m->core;
    const uint32_t *r = c->regs;
    o->gpio_o = r[GPIO_OUTPUT / 4] & ~r[GPIO_MODE / 4];
    o->gpio_oe = r[GPIO_DIRECTION / 4] & ~(r[GPIO_MODE / 4] & r[GPIO_OUTPUT / 4]);
    o->irq_o = (r[GPIO_TR_STAT / 4] & r[GPIO_IRQ_ENA / 4]) != 0;
    uint32_t edge = r[GPIO_TR_TYPE / 4];
    uint32_t level = r[GPIO_INPUT / 4];
    c->events = (r[GPIO_TR_LVL0 / 4] & ~level & (~edge | c->previous)) |
                (r[GPIO_TR_LVL1 / 4] & level & (~edge | ~c->previous));
}

/* Synchronize external pins in two stages. Hardware set wins over software clear. */
static void core_after(peripheral_design *m, const peripheral_input *i, const peripheral_output *o)
{
    (void)o;
    core_state *c = &m->core;
    c->previous = c->regs[GPIO_INPUT / 4];
    c->regs[GPIO_INPUT / 4] = c->sync_first;
    c->sync_first = i->gpio_i & c->pin_mask;
    c->regs[GPIO_TR_STAT / 4] |= c->events;
}

/* Keep the D response stable until the initiator accepts it. */
static void bus_tick(peripheral_design *m, bus_state *s, const peripheral_input *i,
                     peripheral_output *o)
{
    if (i->reset)
        return;
    o->a_ready = !s->valid;
    if (s->valid) {
        o->d_valid = true;
        o->d_opcode = s->get ? 1 : 0;
        o->d_size = s->size;
        o->d_source = s->source;
        o->d_denied = s->denied;
        o->d_corrupt = s->denied && s->get;
        o->d_data = s->data;
        if (i->d_ready)
            s->valid = false;
    }
    if (i->a_valid && o->a_ready) {
        const unsigned select = lanes(i->a_address, i->a_size);
        const bool get = i->a_opcode == 4;
        const bool full = i->a_opcode == 0;
        const bool partial = i->a_opcode == 1;
        peripheral_status status = PERIPHERAL_ACCESS_ERROR;
        s->data = 0;
        if (select && !i->a_param && !i->a_corrupt && i->a_mask <= 15 &&
            i->a_source < (1u << m->config.id_width) &&
            (((get || full) && i->a_mask == select) || (partial && !(i->a_mask & ~select)))) {
            if (get)
                status = read_word(m, i->a_address, select, true, &s->data);
            else
                status = write_word(m, i->a_address, i->a_mask, i->a_data);
        }
        s->valid = true;
        s->denied = status != PERIPHERAL_OK;
        s->get = get;
        s->size = i->a_size;
        s->source = i->a_source;
    }
}

peripheral_config peripheral_defaults(void)
{
    peripheral_config options = {0};
    options.base_addr = 0;
    options.id_width = 4;
    options.timeout = 32;
    options.gpio_width = 32;
    return options;
}

peripheral_design *peripheral_create(const peripheral_config *config)
{
    peripheral_design *m = (peripheral_design *)calloc(1, sizeof(*m));
    if (!m)
        return NULL;
    m->config = config ? *config : peripheral_defaults();
    if (m->config.base_addr % 4 || m->config.id_width < 1 || m->config.id_width > 16 ||
        !m->config.timeout || !core_init(m) ||
        (uint64_t)m->config.base_addr + m->window > UINT64_C(0x100000000) ||
        1 > SIZE_MAX / sizeof(*m->ports)) {
        peripheral_destroy(m);
        return NULL;
    }
    m->ports = (bus_state *)calloc(1, sizeof(*m->ports));
    if (!m->ports) {
        peripheral_destroy(m);
        return NULL;
    }
    core_reset(m);
    return m;
}

void peripheral_destroy(peripheral_design *m)
{
    if (m) {
        core_destroy(m);
        free(m->ports);
        free(m);
    }
}

/* Keep unmapped addresses distinct from access errors for protocols with both codes. */
static bool in_window(const peripheral_design *m, uint32_t address)
{
    return address >= m->config.base_addr && address - m->config.base_addr < m->window;
}

static peripheral_status read_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                   bool commit, uint32_t *value)
{
    *value = 0;
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    peripheral_status status = core_read(m, offset, strobe, commit, value);
    *value &= byte_mask(strobe);
    return status;
}

static peripheral_status write_word(peripheral_design *m, uint32_t address, unsigned strobe,
                                    uint32_t data)
{
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    return core_write(m, offset, strobe, data);
}

peripheral_status peripheral_peek(peripheral_design *m, uint32_t address, uint32_t *value)
{
    if (!m || !value)
        return PERIPHERAL_ACCESS_ERROR;
    return read_word(m, address, 15, false, value);
}

uint64_t peripheral_cycle(const peripheral_design *m)
{
    return m->cycle;
}

peripheral_output peripheral_tick(peripheral_design *m, peripheral_input i)
{
    const bool reset = i.reset;
    bus_state *s = m->ports;
    if (reset) {
        memset(s, 0, 1 * sizeof(*s));
        core_reset(m);
    }
    peripheral_output o = {0};
    core_before(m, &i, &o);
    bus_tick(m, s, &i, &o);
    if (!reset)
        core_after(m, &i, &o);
    ++m->cycle;
    return o;
}

peripheral_status peripheral_transfer(peripheral_design *m, bool write, uint32_t offset,
                                      unsigned bytes, uint32_t *value)
{
    if (!m || !value || (bytes != 1 && bytes != 2 && bytes != 4))
        return PERIPHERAL_ACCESS_ERROR;
    uint64_t address = (uint64_t)m->config.base_addr + offset;
    unsigned size = bytes == 4 ? 2 : bytes - 1;
    unsigned mask = lanes(address, size);
    if (!mask || (write && bytes < 4 && *value > ((1u << (8 * bytes)) - 1)))
        return PERIPHERAL_ACCESS_ERROR;

    const unsigned shift = 8 * (address & 3);
    uint32_t data = write ? *value << shift : 0;
    peripheral_status status = drive_transfer(m, write, (uint32_t)address, size, mask, &data);
    if (status == PERIPHERAL_OK && !write)
        *value = (data & byte_mask(mask)) >> shift;
    return status;
}

static peripheral_status drive_transfer(peripheral_design *m, bool write, uint32_t address,
                                        unsigned size, unsigned mask, uint32_t *value)
{
    peripheral_input i = {0};

    i.a_valid = true;
    i.a_address = address;
    i.a_opcode = write ? 0 : 4;
    i.a_size = size;
    i.a_mask = mask;
    i.a_data = *value;
    i.d_ready = true;
    bool accepted = false;
    for (unsigned cycle = 0; cycle < m->config.timeout; ++cycle) {
        peripheral_output o = peripheral_tick(m, i);
        if (accepted && o.d_valid) {
            if (!write)
                *value = o.d_data;
            return o.d_denied ? PERIPHERAL_ACCESS_ERROR : PERIPHERAL_OK;
        }
        if (o.a_ready) {
            accepted = true;
            i.a_valid = false;
        }
    }
    return PERIPHERAL_TIMEOUT;
}
