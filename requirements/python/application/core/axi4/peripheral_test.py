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

from pathlib import Path
import sys

# Load the model paired with this bus test regardless of the working directory.
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / 'library' / 'core' / 'axi4'))

from peripheral_design import PeripheralDesign, Register


def access(bus, offset, data=None):
    """Drive one register transfer and check its protocol response."""
    address = bus.base_addr + offset
    if data is not None:
        assert bus.tick(wvalid=True, wdata=data)['wready']
        assert bus.tick(awvalid=True, awaddr=address)['awready']
        out = bus.tick(bready=True)
        assert out['bvalid'] and out['bresp'] == 0
        return 0
    assert bus.tick(arvalid=True, araddr=address)['arready']
    out = bus.tick(rready=True)
    assert out['rvalid'] and out['rresp'] == 0
    return out['rdata']


def self_test():
    bus = PeripheralDesign(gpio_width=19)
    out = bus.tick()
    assert (out['gpio_o'], out['gpio_oe'], out['irq_o']) == (0, 0, False)

    # Program the pad drivers through the bus. Pins 1 and 17 are open-drain.
    access(bus, Register.MODE, 0x20002)
    access(bus, Register.DIRECTION, 0x70007)
    access(bus, Register.OUTPUT, 0xFFFFFFFF)
    assert access(bus, Register.OUTPUT) == 0x7FFFF
    out = bus.tick()
    assert (out['gpio_o'], out['gpio_oe']) == (0x5FFFD, 0x50005)
    access(bus, Register.OUTPUT, 0x20000)
    out = bus.tick()
    assert (out['gpio_o'], out['gpio_oe']) == (0, 0x50007)

    # Two sample stages separate the pad level from INPUT.
    read = lambda reg: bus.read_word(bus.base_addr + reg)
    write = lambda reg, value: bus.write_word(bus.base_addr + reg, value)
    bus.tick(gpio_i=0x71234)
    assert read(Register.INPUT) == 0
    bus.tick(gpio_i=0x71234)
    assert read(Register.INPUT) == 0x71234 and read(Register.OUTPUT) == 0x20000
    for _ in range(3):
        bus.tick()

    # Capture edges even when the interrupt output is masked.
    access(bus, Register.TR_TYPE, 3)
    access(bus, Register.TR_LVL0, 1)
    access(bus, Register.TR_LVL1, 3)
    for _ in range(4):
        assert not bus.tick(gpio_i=3)['irq_o']
    assert read(Register.TR_STAT) == 3
    write(Register.IRQ_ENA, 1)
    assert bus.tick(gpio_i=3)['irq_o']
    write(Register.TR_STAT, 1)
    assert not bus.tick(gpio_i=3)['irq_o']
    assert read(Register.TR_STAT) == 2
    for _ in range(3):
        assert not bus.tick(gpio_i=2)['irq_o']
    assert bus.tick(gpio_i=2)['irq_o']
    write(Register.TR_STAT, 3)
    assert read(Register.TR_STAT) == 0

    # Active levels re-latch after a write-one-to-clear until the levels change.
    write(Register.TR_LVL0, 0x20001)
    write(Register.TR_LVL1, 0x40003)
    write(Register.IRQ_ENA, 0x60000)
    for _ in range(4):
        bus.tick(gpio_i=0x40002)
    assert read(Register.TR_STAT) == 0x60000
    write(Register.TR_STAT, 0x60000)
    bus.tick(gpio_i=0x40002)
    assert read(Register.TR_STAT) == 0x60000
    for _ in range(4):
        bus.tick(gpio_i=0x20002)
    write(Register.TR_STAT, 0x20000)
    assert read(Register.TR_STAT) == 0x40000
    write(Register.TR_STAT, 0x40000)
    assert not bus.tick(gpio_i=0x20002)['irq_o']

    bus.tick(aresetn=False)
    assert access(bus, Register.DIRECTION) == access(bus, Register.TR_STAT) == 0
    print('AXI4 GPIO tests passed')


if __name__ == '__main__':
    self_test()
