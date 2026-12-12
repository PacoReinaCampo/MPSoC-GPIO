// Copyright (c) 2022-2023 by the author(s)
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
// Author(s):
// Paco Reina Campo <pacoreinacampo@queenfield.tech>

package lifecycle.gpio.bb

import chisel3._
import chisel3.util._

// Normalize each bus beat into a byte-masked access to the peripheral.
class RegisterAccess extends Bundle {
  val active = Output(Bool())
  val commit = Output(Bool())
  val write = Output(Bool())
  val address = Output(UInt(32.W))
  val data = Output(UInt(32.W))
  val lanes = Output(UInt(4.W))
  val readData = Input(UInt(32.W))
  val response = Input(UInt(2.W))
}

object ByteLanes {
  def mask(lanes: UInt): UInt = Cat((3 to 0 by -1).map(lane => Fill(8, lanes(lane))))

  def aligned(address: UInt, size: UInt): Bool =
    size === 0.U || (size === 1.U && !address(0)) ||
      (size === 2.U && address(1, 0) === 0.U)

  def select(address: UInt, size: UInt): UInt = {
    val lanes = MuxLookup(size, 0.U(4.W))(Seq(0.U -> 1.U, 1.U -> 3.U, 2.U -> 15.U))
    (lanes << address(1, 0))(3, 0)
  }
}

class BusPort() extends Bundle {
  val per_en = Input(Bool())
  val per_addr = Input(UInt(14.W))
  val per_din = Input(UInt(16.W))
  val per_we = Input(UInt(2.W))
  val per_dout = Output(UInt(16.W))
}

// A single protocol endpoint. Chisel reset clears pending bus transactions.
class BusAdapter() extends Module {
  val io = IO(new Bundle {
    val bus = new BusPort()
    val register = new RegisterAccess
  })
  // BackBone addresses 16-bit words. Preserve the upper half of a split read.
  val address = Cat(io.bus.per_addr, 0.U(1.W))
  val upper = io.bus.per_addr(0)
  val writing = io.bus.per_we.orR
  val saved = RegInit(false.B)
  val savedAddress = Reg(UInt(13.W))
  val savedHigh = Reg(UInt(16.W))
  val hit = saved && upper && io.bus.per_addr(13, 1) === savedAddress

  io.register.active := io.bus.per_en && !reset.asBool && (writing || !hit)
  io.register.commit := io.register.active && io.register.response === 0.U
  io.register.address := address
  io.register.write := writing
  io.register.data := Mux(upper, Cat(io.bus.per_din, 0.U(16.W)), io.bus.per_din)
  io.register.lanes := Mux(writing, Mux(upper, Cat(io.bus.per_we, 0.U(2.W)), io.bus.per_we), 15.U)
  io.bus.per_dout := 0.U
  when(io.bus.per_en && !writing && !reset.asBool) {
    when(hit) {
      io.bus.per_dout := savedHigh
    }.elsewhen(io.register.response === 0.U) {
      io.bus.per_dout := Mux(upper, io.register.readData(31, 16), io.register.readData(15, 0))
    }
  }
  when(io.bus.per_en && !reset.asBool) {
    saved := !writing && !upper && io.register.response === 0.U
    when(!writing && !upper) {
      savedAddress := io.bus.per_addr(13, 1)
      savedHigh := io.register.readData(31, 16)
    }
  }
}

// Bus reset clears protocol and peripheral state. RAM contents survive bus reset.
class PeripheralDesign(baseAddress: BigInt = 384, gpioWidth: Int = 32) extends Module {
  require(baseAddress >= 0 && baseAddress % 4 == 0 && baseAddress < BigInt("32768"))
  val io = IO(new Bundle {
    val busReset = Input(Bool())
    val bus = Vec(1, new BusPort())
    val gpio_i = Input(UInt(gpioWidth.W))
    val gpio_o = Output(UInt(gpioWidth.W))
    val gpio_oe = Output(UInt(gpioWidth.W))
    val irq = Output(Bool())
  })

  val activeReset = reset.asBool || io.busReset
  val adapters = Seq.fill(1)(withReset(activeReset) { Module(new BusAdapter()) })
  for (port <- 0 until 1) {
    adapters(port).io.bus <> io.bus(port)
  }

  withReset(activeReset) {
    require(gpioWidth >= 1 && gpioWidth <= 32)
    def pinRegister(): UInt = RegInit(0.U(gpioWidth.W))
    val mode = pinRegister()
    val direction = pinRegister()
    val output = pinRegister()
    val stageFirst = pinRegister()
    val synchronizedInput = pinRegister()
    val previousInput = pinRegister()
    val edge = pinRegister()
    val low = pinRegister()
    val high = pinRegister()
    val pending = pinRegister()
    val irqEnable = pinRegister()
    val clear = WireDefault(0.U(gpioWidth.W))

    // Synchronize external pins and retain the preceding sample for edge triggers.
    stageFirst := io.gpio_i
    synchronizedInput := stageFirst
    previousInput := synchronizedInput
    val lowEvent = low & ~synchronizedInput & (~edge | previousInput)
    val highEvent = high & synchronizedInput & (~edge | ~previousInput)
    pending := (pending & ~clear) | lowEvent | highEvent

    // Open-drain output drives low or releases the pin.
    io.gpio_o := output & ~mode
    io.gpio_oe := direction & ~(mode & output)
    io.irq := (pending & irqEnable).orR

    for (port <- (0 until 1).reverse) {
      val access = adapters(port).io.register
      val address = access.address
      val offset = (address - baseAddress.U(32.W)) & "hfffffffc".U
      val mask = ByteLanes.mask(access.lanes)
      val maskedData = access.data & mask
      val write = access.commit && access.write && mask.orR
      def merge(value: UInt): UInt = (value.pad(32) & ~mask) | maskedData
      def outside(window: BigInt): Bool = {
        require(baseAddress + window <= BigInt("32768"))
        address < baseAddress.U || offset >= window.U
      }

      val value = MuxLookup(offset, 0.U(32.W))(Seq(
        0.U -> mode, 4.U -> direction, 8.U -> output, 12.U -> synchronizedInput,
        16.U -> edge, 20.U -> low, 24.U -> high, 28.U -> pending, 32.U -> irqEnable
      ))
      access.readData := value & mask
      access.response := Mux(outside(36), 3.U,
        Mux(offset === 12.U && access.write && mask.orR, 2.U, 0.U))

      when(write) {
        switch(offset) {
          is(0.U) { mode := merge(mode)(gpioWidth - 1, 0) }
          is(4.U) { direction := merge(direction)(gpioWidth - 1, 0) }
          is(8.U) { output := merge(output)(gpioWidth - 1, 0) }
          is(16.U) { edge := merge(edge)(gpioWidth - 1, 0) }
          is(20.U) { low := merge(low)(gpioWidth - 1, 0) }
          is(24.U) { high := merge(high)(gpioWidth - 1, 0) }
          is(28.U) { clear := maskedData(gpioWidth - 1, 0) }
          is(32.U) { irqEnable := merge(irqEnable)(gpioWidth - 1, 0) }
        }
      }
    }
  }
}
