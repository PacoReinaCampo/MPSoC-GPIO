###################################################################################
## Copyright (c) 2022-2023 by the author(s)                                      ##
##                                                                               ##
## Permission is hereby granted, free of charge, to any person obtaining a copy  ##
## of this software and associated documentation files (the "Software"), to deal ##
## in the Software without restriction, including without limitation the rights  ##
## to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     ##
## copies of the Software, and to permit persons to whom the Software is         ##
## furnished to do so, subject to the following conditions:                      ##
##                                                                               ##
## The above copyright notice and this permission notice shall be included in    ##
## all copies or substantial portions of the Software.                           ##
##                                                                               ##
## THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    ##
## IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      ##
## FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   ##
## AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        ##
## LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, ##
## OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     ##
## THE SOFTWARE.                                                                 ##
##                                                                               ##
## ============================================================================= ##
## Author(s):                                                                    ##
##   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           ##
##                                                                               ##
###################################################################################

"""Cycle-based GPIO model with the HDL reference register map.

Drive the sampled pad level with gpio_i. The returned gpio_o and gpio_oe are
the pad-driver value and enable. Each bus tick returns pre-edge outputs.
"""

from enum import IntEnum


class Register(IntEnum):
    """Byte offsets from the bus base address."""

    MODE = 0
    DIRECTION = 4
    OUTPUT = 8
    INPUT = 12
    TR_TYPE = 16
    TR_LVL0 = 20
    TR_LVL1 = 24
    TR_STAT = 28
    IRQ_ENA = 32


class BusAccessError(Exception):
    """Distinguish an unmapped address from a rejected register access."""

    def __init__(self, message, decode=False):
        super().__init__(message)
        self.decode = decode


class GPIO:
    """Configurable pin bank with two input sampling stages and sticky events."""

    def __init__(self, gpio_width):
        if not isinstance(gpio_width, int) or not 1 <= gpio_width <= 32:
            raise ValueError('GPIO width must be between 1 and 32')
        self.pin_mask = (1 << gpio_width) - 1
        self.reset()

    def reset(self):
        # Reset leaves every pin configured as an input and disables all triggers.
        self.mode = self.direction = self.out_latch = 0
        self.sync_first = self.sync_level = self.previous_level = 0
        self.trigger_edge = self.trigger_low = self.trigger_high = 0
        self.pending = self.irq_enable = 0

    def read_reg(self, reg):
        return {
            Register.MODE: self.mode,
            Register.DIRECTION: self.direction,
            Register.OUTPUT: self.out_latch,
            Register.INPUT: self.sync_level,
            Register.TR_TYPE: self.trigger_edge,
            Register.TR_LVL0: self.trigger_low,
            Register.TR_LVL1: self.trigger_high,
            Register.TR_STAT: self.pending,
            Register.IRQ_ENA: self.irq_enable,
        }[reg]

    def write_reg(self, reg, data, mask):
        # Merge enabled bytes. TR_STAT clears only the bits written as ones.
        value = ((self.read_reg(reg) & ~mask) | (data & mask)) & self.pin_mask
        if reg == Register.MODE:
            self.mode = value
        elif reg == Register.DIRECTION:
            self.direction = value
        elif reg == Register.OUTPUT:
            self.out_latch = value
        elif reg == Register.TR_TYPE:
            self.trigger_edge = value
        elif reg == Register.TR_LVL0:
            self.trigger_low = value
        elif reg == Register.TR_LVL1:
            self.trigger_high = value
        elif reg == Register.TR_STAT:
            self.pending &= ~(data & mask)
        elif reg == Register.IRQ_ENA:
            self.irq_enable = value
        else:
            raise BusAccessError('INPUT is read-only')

    def outputs(self):
        # Open-drain pins release the driver when the output latch is high.
        return dict(
            gpio_o=self.out_latch & ~self.mode,
            gpio_oe=self.direction & ~(self.mode & self.out_latch),
            irq_o=bool(self.pending & self.irq_enable),
        )

    def events(self):
        # Level triggers test the synchronized value. Edge triggers also compare its history.
        low = ~self.sync_level & (~self.trigger_edge | self.previous_level)
        high = self.sync_level & (~self.trigger_edge | ~self.previous_level)
        return (self.trigger_low & low) | (self.trigger_high & high)

    def advance(self, pad, events):
        if not isinstance(pad, int) or not 0 <= pad <= self.pin_mask:
            raise ValueError('gpio_i must fit the configured width')
        self.previous_level = self.sync_level
        self.sync_level = self.sync_first
        self.sync_first = pad
        # Capture events even when IRQ is masked. Hardware set wins over software clear.
        self.pending |= events


class GPIOBus:
    """Shared little-endian MMIO operations for the UART-derived adapters."""

    def __init__(self, base_addr=0, gpio_width=32):
        if not isinstance(base_addr, int) or not 0 <= base_addr <= 0xFFFFFFDC or base_addr % 4:
            raise ValueError('The 36-byte GPIO window must be aligned and fit in the address space')
        self.base_addr = base_addr
        self.gpio_width = gpio_width
        self.gpio = GPIO(gpio_width)

    def reset_core(self):
        self.gpio.reset()

    def decode(self, address):
        if not isinstance(address, int) or not self.base_addr <= address < self.base_addr + 36:
            raise BusAccessError('Unmapped register address', decode=True)
        return Register((address - self.base_addr) & ~3)

    @staticmethod
    def lanes(address, size):
        """Return byte lanes for a naturally aligned 1-, 2-, or 4-byte transfer."""
        if (not isinstance(size, int) or size not in (0, 1, 2) or not isinstance(address, int)
                or not 0 <= address <= 0xFFFFFFFF or address % (1 << size)):
            raise BusAccessError('Unsupported transfer size or alignment')
        return ((1 << (1 << size)) - 1) << (address & 3)

    @staticmethod
    def byte_mask(strobe):
        if not isinstance(strobe, int) or not 0 <= strobe <= 15:
            raise BusAccessError('Invalid byte enable')
        return sum(0xFF << (8 * lane) for lane in range(4) if strobe & (1 << lane))

    def read_word(self, address, lanes=15):
        return self.gpio.read_reg(self.decode(address)) & self.byte_mask(lanes)

    def write_word(self, address, data, strobe=15):
        reg = self.decode(address)
        if not isinstance(data, int) or not 0 <= data <= 0xFFFFFFFF:
            raise BusAccessError('Invalid write data')
        mask = self.byte_mask(strobe)
        if mask:
            self.gpio.write_reg(reg, data, mask)


PUT_FULL_DATA, PUT_PARTIAL_DATA, GET = 0, 1, 4
ACCESS_ACK, ACCESS_ACK_DATA = 0, 1


class GPIOTileLink(GPIOBus):
    # Initialize the GPIO and the TileLink UL interface state.
    def __init__(self, base_addr=0, gpio_width=32, source_width=4):
        super().__init__(base_addr, gpio_width)
        if not isinstance(source_width, int) or not 1 <= source_width <= 16:
            raise ValueError('TileLink source width must be between 1 and 16')
        self.source_width = source_width
        self.response = None

    # Validate an A-channel request and keep the D-channel response stable until accepted.
    def tick(
        self,
        *,
        a_valid=False,
        a_opcode=GET,
        a_param=0,
        a_size=2,
        a_source=0,
        a_address=0,
        a_mask=15,
        a_data=0,
        a_corrupt=False,
        d_ready=False,
        reset=False,
        gpio_i=0,
    ):
        if reset:
            self.response = None
            self.reset_core()
        out = dict(a_ready=not reset and self.response is None,
                   d_valid=self.response is not None, d_opcode=ACCESS_ACK,
                   d_param=0, d_size=0, d_source=0, d_sink=0, d_denied=False,
                   d_data=0, d_corrupt=False)
        out.update(self.gpio.outputs())
        events = self.gpio.events()
        if self.response is not None:
            out.update(self.response)
        if reset:
            return out
        if out['d_valid'] and d_ready:
            self.response = None
        if a_valid and out['a_ready']:
            data, denied = 0, False
            is_get = a_opcode == GET
            try:
                lanes = self.lanes(a_address, a_size)
                if (a_param or a_corrupt or not 0 <= a_mask <= 15
                        or not 0 <= a_source < 1 << self.source_width):
                    raise BusAccessError('Invalid or corrupt A channel request')
                if a_opcode in (GET, PUT_FULL_DATA) and a_mask != lanes:
                    raise BusAccessError('Invalid full-transfer mask')
                if a_opcode == PUT_PARTIAL_DATA and a_mask & ~lanes:
                    raise BusAccessError('Partial mask outside transfer lanes')
                if is_get:
                    data = self.read_word(a_address, lanes)
                elif a_opcode in (PUT_FULL_DATA, PUT_PARTIAL_DATA):
                    self.write_word(a_address, a_data, a_mask)
                else:
                    raise BusAccessError('Unsupported TL-UL opcode')
            except BusAccessError:
                denied = True
            self.response = dict(d_opcode=ACCESS_ACK_DATA if is_get else ACCESS_ACK,
                                 d_size=a_size, d_source=a_source, d_denied=denied,
                                 d_data=data, d_corrupt=denied and is_get)
        self.gpio.advance(gpio_i, events)
        return out


PeripheralDesign = GPIOTileLink
