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


OKAY, SLVERR, DECERR = 0, 2, 3
FIXED, INCR, WRAP = 0, 1, 2


class GPIOAXI4(GPIOBus):
    # Initialize the GPIO and the AXI4 interface state.
    def __init__(self, base_addr=0, gpio_width=32, id_width=4):
        super().__init__(base_addr, gpio_width)
        if not isinstance(id_width, int) or not 1 <= id_width <= 16:
            raise ValueError('AXI ID width must be between 1 and 16')
        self.id_width = id_width
        self._clear()

    # Discard outstanding AXI4 channel state on reset.
    def _clear(self):
        self.aw = self.ar = self.w = self.b = self.r = None

    # Validate the burst and compute beat addresses without crossing a 4 KiB boundary.
    def _burst(self, address, length, size, burst, ident, lock):
        count = length + 1
        valid = (0 <= length <= 255 and size in (0, 1, 2) and 0 <= address <= 0xFFFFFFFF
                 and not address % (1 << size) and burst in (FIXED, INCR, WRAP)
                 and not lock and 0 <= ident < 1 << self.id_width
                 and (burst != FIXED or count <= 16)
                 and (burst != WRAP or count in (2, 4, 8, 16)))
        addresses = []
        if valid:
            step = 1 << size
            boundary = address // (count * step) * (count * step)
            for i in range(count):
                a = address if burst == FIXED else address + i * step
                if burst == WRAP:
                    a = boundary + (a - boundary) % (count * step)
                addresses.append(a)
            valid = all(a // 4096 == address // 4096 and
                        (a + step - 1) // 4096 == address // 4096 for a in addresses)
        return dict(addresses=addresses if valid else [], count=max(1, min(count, 256)), index=0,
                    size=size, ident=ident, resp=OKAY if valid else SLVERR)

    # Translate an address decode or register access failure to an AXI4 response.
    @staticmethod
    def _error(exc):
        return DECERR if exc.decode else SLVERR

    # Buffer independent address and data handshakes and hold B and R responses under backpressure.
    def tick(
        self,
        *,
        awvalid=False,
        awaddr=0,
        awlen=0,
        awsize=2,
        awburst=INCR,
        awid=0,
        awlock=0,
        wvalid=False,
        wdata=0,
        wstrb=15,
        wlast=True,
        bready=False,
        arvalid=False,
        araddr=0,
        arlen=0,
        arsize=2,
        arburst=INCR,
        arid=0,
        arlock=0,
        rready=False,
        aresetn=True,
        gpio_i=0,
    ):
        if not aresetn:
            self._clear()
            self.reset_core()
        out = dict(awready=bool(aresetn and self.aw is None and self.b is None),
                   wready=bool(aresetn and self.w is None and self.b is None),
                   arready=bool(aresetn and self.ar is None and self.r is None),
                   bvalid=self.b is not None, bid=self.b[0] if self.b else 0,
                   bresp=self.b[1] if self.b else OKAY,
                   rvalid=self.r is not None, rid=self.r[0] if self.r else 0,
                   rdata=self.r[1] if self.r else 0, rresp=self.r[2] if self.r else OKAY,
                   rlast=self.r[3] if self.r else False)
        out.update(self.gpio.outputs())
        events = self.gpio.events()
        if not aresetn:
            return out
        if out['bvalid'] and bready:
            self.b = None
        if out['rvalid'] and rready:
            if self.r[3]:
                self.ar = None
            self.r = None
        if awvalid and out['awready']:
            self.aw = self._burst(awaddr, awlen, awsize, awburst, awid, awlock)
        if wvalid and out['wready']:
            self.w = (wdata, wstrb, bool(wlast))
        if arvalid and out['arready']:
            self.ar = self._burst(araddr, arlen, arsize, arburst, arid, arlock)
        # An elastic W buffer permits data to arrive before its address.
        if self.aw is not None and self.w is not None:
            t = self.aw
            data, strobe, last = self.w
            expected = t['index'] == t['count'] - 1
            if last != expected:
                t['resp'] = max(t['resp'], SLVERR)
            elif t['addresses']:
                a = t['addresses'][t['index']]
                try:
                    if strobe & ~self.lanes(a, t['size']):
                        raise BusAccessError('Strobe outside transfer lanes')
                    self.write_word(a, data, strobe)
                except BusAccessError as exc:
                    t['resp'] = max(t['resp'], self._error(exc))
            self.w = None
            t['index'] += 1
            # Early WLAST is a malformed master transaction; terminate defensively.
            if expected or last:
                self.b = (t['ident'], t['resp'])
                self.aw = None
        elif self.ar is not None and self.r is None:
            t = self.ar
            data, resp = 0, t['resp']
            if t['addresses']:
                a = t['addresses'][t['index']]
                try:
                    data = self.read_word(a, self.lanes(a, t['size']))
                except BusAccessError as exc:
                    resp = self._error(exc)
            t['index'] += 1
            self.r = (t['ident'], data, resp, t['index'] == t['count'])
        self.gpio.advance(gpio_i, events)
        return out


PeripheralDesign = GPIOAXI4
