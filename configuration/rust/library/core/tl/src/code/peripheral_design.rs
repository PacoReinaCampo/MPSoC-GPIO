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

// Status is the result of an MMIO or blocking bus transaction.
pub type Status = u32;

pub const STATUS_OK: Status = 0;
pub const STATUS_ACCESS_ERROR: Status = 2;
pub const STATUS_DECODE_ERROR: Status = 3;
pub const STATUS_TIMEOUT: Status = 4;

// Config controls the address window, bus timing, and peripheral capacity.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Config {
    pub base_addr: u32,
    pub wait_states: u32,
    pub id_width: u32,
    pub timeout: u32,
    pub word_addressed: bool,
    pub gpio_width: u32,
}

pub const GPIO_MODE: u32 = 0;
pub const GPIO_DIRECTION: u32 = 4;
pub const GPIO_OUTPUT: u32 = 8;
pub const GPIO_INPUT: u32 = 12;
pub const GPIO_TR_TYPE: u32 = 16;
pub const GPIO_TR_LVL0: u32 = 20;
pub const GPIO_TR_LVL1: u32 = 24;
pub const GPIO_TR_STAT: u32 = 28;
pub const GPIO_IRQ_ENA: u32 = 32;

// Input models tileLink UL A opcodes are 0 (PutFullData), 1 (PutPartialData) and 4 (Get).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub struct Input {
    pub reset: bool,
    pub a_valid: bool,
    pub a_corrupt: bool,
    pub d_ready: bool,
    pub a_address: u32,
    pub a_data: u32,
    pub a_opcode: u32,
    pub a_param: u32,
    pub a_size: u32,
    pub a_source: u32,
    pub a_mask: u32,
    pub gpio_in: u32,
}

// Output contains the observed signals for a bus cycle.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub struct Output {
    pub a_ready: bool,
    pub d_valid: bool,
    pub d_denied: bool,
    pub d_corrupt: bool,
    pub d_data: u32,
    pub d_opcode: u32,
    pub d_param: u32,
    pub d_size: u32,
    pub d_source: u32,
    pub d_sink: u32,
    pub gpio_out: u32,
    pub gpio_enable: u32,
    pub irq: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
struct BusState {
    valid: bool,
    denied: bool,
    get: bool,
    data: u32,
    size: u32,
    source: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
struct CoreState {
    regs: [u32; 9],
    sync_first: u32,
    previous: u32,
    events: u32,
    pin_mask: u32,
}

// Model holds the peripheral and bus state.
#[derive(Debug)]
pub struct Model {
    config: Config,
    core: CoreState,
    ports: Vec<BusState>,
    cycle: u64,
    window: u64,
}

// Expand four byte enables to the corresponding little-endian data lanes.
fn byte_mask(strobe: u32) -> u32 {
    let mut mask: u32 = 0;
    for lane in 0..4 {
        if strobe & 1 << lane != 0 {
            mask |= 0xff << 8 * lane;
        }
    }
    mask
}

// Convert a naturally aligned size code into a nonzero byte-lane mask.
fn lanes(address: u64, size: u32) -> u32 {
    if size > 2 || address > 0xffffffff {
        return 0;
    }
    let bytes: u32 = 1 << size;
    if address & (bytes - 1) as u64 != 0 {
        return 0;
    }
    (1 << bytes) - 1 << (address & 3)
}

fn core_reset(m: &mut Model) {
    m.core = CoreState::default();
    m.core.pin_mask = 0xffffffff >> 32 - m.config.gpio_width;
}

fn core_read(m: &Model, offset: u32, _strobe: u32, _commit: bool, value: &mut u32) -> Status {
    *value = m.core.regs[(offset / 4) as usize];
    STATUS_OK
}

fn core_write(m: &mut Model, offset: u32, strobe: u32, data: u32) -> Status {
    let mask = byte_mask(strobe);
    let reg = &mut m.core.regs[(offset / 4) as usize];
    if mask == 0 {
        return STATUS_OK;
    }
    if offset == GPIO_INPUT {
        return STATUS_ACCESS_ERROR;
    }
    if offset == GPIO_TR_STAT {
        *reg &= !(data & mask);
    } else {
        *reg = (*reg & !mask | data & mask) & m.core.pin_mask;
    }
    STATUS_OK
}

// Sample open-drain outputs and edge/level triggers before MMIO updates.
fn core_before(m: &mut Model, _i: &Input, o: &mut Output) {
    let c = &mut m.core;
    let r = c.regs;
    o.gpio_out = r[GPIO_OUTPUT as usize / 4] & !r[GPIO_MODE as usize / 4];
    o.gpio_enable = r[GPIO_DIRECTION as usize / 4] & !(r[GPIO_MODE as usize / 4] & r[GPIO_OUTPUT as usize / 4]);
    o.irq = r[GPIO_TR_STAT as usize / 4] & r[GPIO_IRQ_ENA as usize / 4] != 0;
    let edge = r[GPIO_TR_TYPE as usize / 4];
    let level = r[GPIO_INPUT as usize / 4];
    c.events = r[GPIO_TR_LVL0 as usize / 4] & !level & (!edge | c.previous) | r[GPIO_TR_LVL1 as usize / 4] & level & (!edge | !c.previous);
}

// Synchronize external pins in two stages. Hardware set wins over software clear.
fn core_after(m: &mut Model, i: &Input, _o: &Output) {
    let c = &mut m.core;
    c.previous = c.regs[GPIO_INPUT as usize / 4];
    c.regs[GPIO_INPUT as usize / 4] = c.sync_first;
    c.sync_first = i.gpio_in & c.pin_mask;
    c.regs[GPIO_TR_STAT as usize / 4] |= c.events;
}

// Keep the D response stable until the initiator accepts it.
fn bus_tick(m: &mut Model, s: &mut BusState, i: &Input, o: &mut Output) {
    if i.reset {
        return;
    }
    o.a_ready = !s.valid;
    if s.valid {
        o.d_valid = true;
        if s.get {
            o.d_opcode = 1;
        } else {
            o.d_opcode = 0;
        }
        o.d_size = s.size;
        o.d_source = s.source;
        o.d_denied = s.denied;
        o.d_corrupt = s.denied && s.get;
        o.d_data = s.data;
        if i.d_ready {
            s.valid = false;
        }
    }
    if i.a_valid && o.a_ready {
        let lane_mask = lanes(i.a_address as u64, i.a_size);
        let get = i.a_opcode == 4;
        let full = i.a_opcode == 0;
        let partial = i.a_opcode == 1;
        let mut status: Status = STATUS_ACCESS_ERROR;
        s.data = 0;
        if lane_mask != 0
            && i.a_param == 0
            && !i.a_corrupt
            && i.a_mask <= 15
            && i.a_source < 1 << m.config.id_width
            && ((get || full) && i.a_mask == lane_mask || partial && i.a_mask & !lane_mask == 0)
        {
            if get {
                status = read_word(m, i.a_address, lane_mask, true, &mut s.data);
            } else {
                status = write_word(m, i.a_address, i.a_mask, i.a_data);
            }
        }
        s.valid = true;
        s.denied = status != STATUS_OK;
        s.get = get;
        s.size = i.a_size;
        s.source = i.a_source;
    }
}

// Keep unmapped addresses distinct from access errors for protocols with both codes.
fn in_window(m: &Model, address: u32) -> bool {
    address >= m.config.base_addr && ((address - m.config.base_addr) as u64) < m.window
}

fn read_word(m: &mut Model, address: u32, strobe: u32, commit: bool, value: &mut u32) -> Status {
    *value = 0;
    if !in_window(m, address) {
        return STATUS_DECODE_ERROR;
    }
    if strobe > 15 {
        return STATUS_ACCESS_ERROR;
    }
    let offset = address - m.config.base_addr & !0x3;
    let status = core_read(m, offset, strobe, commit, value);
    *value &= byte_mask(strobe);
    status
}

fn write_word(m: &mut Model, address: u32, strobe: u32, data: u32) -> Status {
    if !in_window(m, address) {
        return STATUS_DECODE_ERROR;
    }
    if strobe > 15 {
        return STATUS_ACCESS_ERROR;
    }
    let offset = address - m.config.base_addr & !0x3;
    core_write(m, offset, strobe, data)
}

fn drive_transfer(
    m: &mut Model,
    write: bool,
    address: u32,
    size: u32,
    mask: u32,
    value: &mut u32,
) -> Status {
    let mut i: Input = Input::default();
    i.a_valid = true;
    i.a_address = address;
    if write {
        i.a_opcode = 0;
    } else {
        i.a_opcode = 4;
    }
    i.a_size = size;
    i.a_mask = mask;
    i.a_data = *value;
    i.d_ready = true;
    let mut accepted = false;
    for _ in 0..m.config.timeout {
        let o = m.tick(i);
        if accepted && o.d_valid {
            if !write {
                *value = o.d_data;
            }
            if o.d_denied {
                return STATUS_ACCESS_ERROR;
            }
            return STATUS_OK;
        }
        if o.a_ready {
            accepted = true;
            i.a_valid = false;
        }
    }
    STATUS_TIMEOUT
}

const ADDRESS_LIMIT: u64 = 4294967296;

impl Default for Config {
    fn default() -> Self {
        Self {
            base_addr: 0,
            wait_states: 0,
            id_width: 4,
            timeout: 32,
            word_addressed: false,
            gpio_width: 32,
        }
    }
}

impl Model {
    /// Validates the configuration and initializes an independent cycle model.
    pub fn new(c: Config) -> Result<Self, &'static str> {
        if c.base_addr % 4 != 0 || !(1..=16).contains(&c.id_width) || c.timeout == 0 {
            return Err("invalid bus configuration");
        }
        if !(1..=32).contains(&c.gpio_width) { return Err("invalid GPIO width"); }
        let window = 36;
        if u64::from(c.base_addr) + window > ADDRESS_LIMIT {
            return Err("peripheral window exceeds the bus address space");
        }
        let mut model = Self {
            config: c,
            core: CoreState::default(),
            ports: vec![BusState::default(); 1],
            cycle: 0,
            window,
        };
        core_reset(&mut model);
        Ok(model)
    }

    /// Samples the outputs for one bus cycle, then advances model state.
    pub fn tick(&mut self, input: Input) -> Output {
        if input.reset {
            self.ports.fill(BusState::default());
            core_reset(self);
        }
        let mut state = self.ports[0];
        let mut out = Output::default();
        core_before(self, &input, &mut out);
        bus_tick(self, &mut state, &input, &mut out);
        self.ports[0] = state;
        if !input.reset {
            core_after(self, &input, &out);
        }
        self.cycle = self.cycle.wrapping_add(1);
        out
    }

    /// Returns the number of elapsed model clocks.
    pub fn cycle(&self) -> u64 {
        self.cycle
    }

    /// Reads a right-justified value through the bus at the supplied byte offset.
    pub fn read(&mut self, offset: u32, bytes: u32) -> (u32, Status) {
        let mut value = 0;
        let status = self.transfer(false, offset, bytes, &mut value);
        (value, status)
    }

    /// Writes a right-justified value through the bus at the supplied byte offset.
    pub fn write(&mut self, offset: u32, bytes: u32, mut value: u32) -> Status {
        self.transfer(true, offset, bytes, &mut value)
    }

    /// Inspects a word by absolute byte address without consuming data or advancing the clock.
    pub fn peek(&mut self, address: u32) -> (u32, Status) {
        let mut value = 0;
        let status = read_word(self, address, 15, false, &mut value);
        (value, status)
    }

    fn transfer(&mut self, write: bool, offset: u32, bytes: u32, value: &mut u32) -> Status {
        let size = match bytes {
            1 => 0,
            2 => 1,
            4 => 2,
            _ => return STATUS_ACCESS_ERROR,
        };
        let address = u64::from(self.config.base_addr) + u64::from(offset);
        let mask = lanes(address, size);
        if mask == 0 || (write && bytes < 4 && *value >= (1 << (8 * bytes))) {
            return STATUS_ACCESS_ERROR;
        }
        let shift = 8 * (address & 3);
        let mut data = if write { *value << shift } else { 0 };
        let status = drive_transfer(self, write, address as u32, size, mask, &mut data);
        if status == STATUS_OK && !write {
            *value = (data & byte_mask(mask)) >> shift;
        }
        status
    }
}
