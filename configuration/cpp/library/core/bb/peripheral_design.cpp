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


#include "peripheral_design.hpp"

#include <algorithm>
#include <stdexcept>
#include <vector>

namespace mpsoc
{
namespace gpio
{
namespace bb
{

namespace detail
{
struct BusState {

    bool snapshot, staged;
    std::uint32_t snapshot_addr, staged_addr;
    std::uint16_t high, low;
};

struct CoreState {
    std::uint32_t regs[9];
    std::uint32_t sync_first, previous, events, pin_mask;
};

struct ModelState {
    Config config;
    CoreState core;
    std::vector<BusState> ports;
    std::uint64_t cycle;
    std::uint64_t window;
};

/* Expand four byte enables to the corresponding little-endian data lanes. */
static std::uint32_t byte_mask(unsigned strobe)
{
    std::uint32_t mask = 0;
    for (unsigned lane = 0; lane < 4; ++lane) {
        if (strobe & (1u << lane))
            mask |= UINT32_C(0xff) << (8 * lane);
    }
    return mask;
}

/* Convert a naturally aligned size code into a nonzero byte-lane mask. */
static unsigned lanes(std::uint64_t address, unsigned size)
{
    if (size > 2 || address > UINT32_MAX)
        return 0;
    unsigned bytes = 1u << size;
    if (address & (bytes - 1))
        return 0;
    return ((1u << bytes) - 1) << (address & 3);
}

static bool in_window(const ModelState *m, std::uint32_t address);
static Status drive_transfer(ModelState *m, bool write, std::uint32_t address, unsigned size,
                             unsigned mask, std::uint32_t *value);
static Status read_word(ModelState *m, std::uint32_t address, unsigned strobe, bool commit,
                        std::uint32_t *value);
static Status write_word(ModelState *m, std::uint32_t address, unsigned strobe, std::uint32_t data);

static bool core_init(ModelState *m)
{
    m->window = 36;
    return m->config.gpio_width >= 1 && m->config.gpio_width <= 32;
}

static void core_reset(ModelState *m)
{
    m->core = CoreState{};
    m->core.pin_mask = UINT32_MAX >> (32 - m->config.gpio_width);
}

static Status core_read(ModelState *m, std::uint32_t offset, unsigned strobe, bool commit,
                        std::uint32_t *value)
{
    (void)strobe;
    (void)commit;
    *value = m->core.regs[offset / 4];
    return PERIPHERAL_OK;
}

static Status core_write(ModelState *m, std::uint32_t offset, unsigned strobe, std::uint32_t data)
{
    std::uint32_t mask = byte_mask(strobe);
    std::uint32_t *reg = &m->core.regs[offset / 4];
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
static void core_before(ModelState *m, const Input *i, Output *o)
{
    (void)i;
    CoreState *c = &m->core;
    const std::uint32_t *r = c->regs;
    o->gpio_o = r[GPIO_OUTPUT / 4] & ~r[GPIO_MODE / 4];
    o->gpio_oe = r[GPIO_DIRECTION / 4] & ~(r[GPIO_MODE / 4] & r[GPIO_OUTPUT / 4]);
    o->irq_o = (r[GPIO_TR_STAT / 4] & r[GPIO_IRQ_ENA / 4]) != 0;
    std::uint32_t edge = r[GPIO_TR_TYPE / 4];
    std::uint32_t level = r[GPIO_INPUT / 4];
    c->events = (r[GPIO_TR_LVL0 / 4] & ~level & (~edge | c->previous)) |
                (r[GPIO_TR_LVL1 / 4] & level & (~edge | ~c->previous));
}

/* Synchronize external pins in two stages. Hardware set wins over software clear. */
static void core_after(ModelState *m, const Input *i, const Output *o)
{
    (void)o;
    CoreState *c = &m->core;
    c->previous = c->regs[GPIO_INPUT / 4];
    c->regs[GPIO_INPUT / 4] = c->sync_first;
    c->sync_first = i->gpio_i & c->pin_mask;
    c->regs[GPIO_TR_STAT / 4] |= c->events;
}

/* Preserve a high-half snapshot across the two beats of a word read. */
static void bus_tick(ModelState *m, BusState *s, const Input *i, Output *o)
{
    if (i->reset || !i->per_en)
        return;
    if (i->per_addr >= 16384 || i->per_we > 3 || i->per_din > UINT16_MAX) {
        o->per_error = true;
        return;
    }
    std::uint32_t address = i->per_addr << 1;
    const std::uint32_t word = address & ~UINT32_C(3);
    const unsigned half = address & 2;
    const unsigned shift = 8 * half;
    std::uint32_t data = 0;
    Status status = PERIPHERAL_OK;

    if (i->per_we) {
        s->snapshot = false;
        status = write_word(m, address, i->per_we << half, i->per_din << shift);
    } else if (half && s->snapshot && s->snapshot_addr == word) {
        o->per_dout = s->high;
        s->snapshot = false;
    } else {
        status = read_word(m, word, 15, !half, &data);
        o->per_dout = (std::uint16_t)(data >> shift);
        s->snapshot = !half && status == PERIPHERAL_OK;
        s->snapshot_addr = word;
        s->high = (std::uint16_t)(data >> 16);
    }
    o->per_error = status != PERIPHERAL_OK;
}

/* Keep unmapped addresses distinct from access errors for protocols with both codes. */
static bool in_window(const ModelState *m, std::uint32_t address)
{
    return address >= m->config.base_addr && address - m->config.base_addr < m->window;
}

static Status read_word(ModelState *m, std::uint32_t address, unsigned strobe, bool commit,
                        std::uint32_t *value)
{
    *value = 0;
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const std::uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    Status status = core_read(m, offset, strobe, commit, value);
    *value &= byte_mask(strobe);
    return status;
}

static Status write_word(ModelState *m, std::uint32_t address, unsigned strobe, std::uint32_t data)
{
    if (!in_window(m, address))
        return PERIPHERAL_DECODE_ERROR;
    if (strobe > 15)
        return PERIPHERAL_ACCESS_ERROR;
    const std::uint32_t offset = (address - m->config.base_addr) & ~UINT32_C(3);
    return core_write(m, offset, strobe, data);
}

static Output tick(ModelState *m, const Input &i)
{
    const bool reset = i.reset;
    auto *s = &m->ports.front();
    if (reset) {
        std::fill(m->ports.begin(), m->ports.end(), BusState{});
        core_reset(m);
    }
    Output o{};
    core_before(m, &i, &o);
    bus_tick(m, s, &i, &o);
    if (!reset)
        core_after(m, &i, &o);
    ++m->cycle;
    return o;
}

static Status transfer(ModelState *m, bool write, std::uint32_t offset, unsigned bytes,
                       std::uint32_t *value)
{
    if (bytes != 1 && bytes != 2 && bytes != 4)
        return PERIPHERAL_ACCESS_ERROR;
    std::uint64_t address = static_cast<std::uint64_t>(m->config.base_addr) + offset;
    unsigned size = bytes == 4 ? 2 : bytes - 1;
    unsigned mask = lanes(address, size);
    if (!mask || (write && bytes < 4 && *value > ((1u << (8 * bytes)) - 1)))
        return PERIPHERAL_ACCESS_ERROR;

    const unsigned shift = 8 * (address & 3);
    std::uint32_t data = write ? *value << shift : 0;
    Status status =
        drive_transfer(m, write, static_cast<std::uint32_t>(address), size, mask, &data);
    if (status == PERIPHERAL_OK && !write)
        *value = (data & byte_mask(mask)) >> shift;
    return status;
}

static Status drive_transfer(ModelState *m, bool write, std::uint32_t address, unsigned size,
                             unsigned mask, std::uint32_t *value)
{
    Input i{};

    const std::uint32_t word = address & ~UINT32_C(3);
    unsigned start = size == 2 ? 0 : (address & 2) / 2;
    unsigned end = size == 2 ? 2 : start + 1;
    std::uint32_t result = 0;
    i.per_en = true;
    for (unsigned half = start; half < end; ++half) {
        i.per_addr = (word >> 1) + half;
        i.per_we = write ? (mask >> (2 * half)) & 3 : 0;
        i.per_din = (*value >> (16 * half)) & 65535;
        Output o = tick(m, i);
        if (o.per_error)
            return PERIPHERAL_ACCESS_ERROR;
        result |= static_cast<std::uint32_t>(o.per_dout) << (16 * half);
    }
    if (!write)
        *value = result;
    return PERIPHERAL_OK;
}

} // namespace detail

Config PeripheralDesign::defaults() noexcept
{
    Config options{};
    options.base_addr = 0x180;
    options.id_width = 4;
    options.timeout = 32;
    options.gpio_width = 32;
    return options;
}

PeripheralDesign::PeripheralDesign(const Config &config) : state_(new detail::ModelState{})
{
    auto *m = state_.get();
    m->config = config;
    if (m->config.base_addr % 4 || m->config.id_width < 1 || m->config.id_width > 16 ||
        !m->config.timeout || !detail::core_init(m) ||
        static_cast<std::uint64_t>(m->config.base_addr) + m->window > UINT64_C(0x8000))
        throw std::invalid_argument("Invalid peripheral configuration");

    m->ports.resize(1);
    detail::core_reset(m);
}

PeripheralDesign::~PeripheralDesign() = default;

Output PeripheralDesign::tick(const Input &input)
{
    return detail::tick(state_.get(), input);
}

Status PeripheralDesign::transfer(bool write, std::uint32_t offset, unsigned bytes,
                                  std::uint32_t &value)
{
    return detail::transfer(state_.get(), write, offset, bytes, &value);
}

Status PeripheralDesign::peek(std::uint32_t address, std::uint32_t &value) const
{
    return detail::read_word(state_.get(), address, 15, false, &value);
}

std::uint64_t PeripheralDesign::cycle() const noexcept
{
    return state_->cycle;
}

} // namespace bb
} // namespace gpio
} // namespace mpsoc
