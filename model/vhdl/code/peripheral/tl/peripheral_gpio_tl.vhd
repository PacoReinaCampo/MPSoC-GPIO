-- Register-mapped GPIO reference model for TileLink UL.
-- The pad input is sampled in the bus clock domain.

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Memory-mapped GPIO controller with a TileLink interface.

entity peripheral_gpio_tl is
  generic (
    -- Number of GPIO pins and address mapping options.
    GPIO_WIDTH   : positive              := 32;
    SOURCE_WIDTH : integer               := 4;
    BASE_ADDR    : unsigned(31 downto 0) := x"00000000"
  );
  port (
    -- TileLink clock, reset and transfer signals.
    clk : in    std_logic;
    rst : in    std_logic;

    -- Level interrupt from enabled trigger status bits.
    irq_o : out   std_logic;

    -- TileLink request channel (A).
    a_valid   : in    std_logic;
    a_ready   : out   std_logic;
    a_opcode  : in    std_logic_vector(2 downto 0);
    a_param   : in    std_logic_vector(2 downto 0);
    a_size    : in    std_logic_vector(2 downto 0);
    a_source  : in    std_logic_vector(SOURCE_WIDTH - 1 downto 0);
    a_address : in    std_logic_vector(31 downto 0);
    a_mask    : in    std_logic_vector(3 downto 0);
    a_data    : in    std_logic_vector(31 downto 0);
    a_corrupt : in    std_logic;

    -- TileLink response channel (D).
    d_valid   : out   std_logic;
    d_ready   : in    std_logic;
    d_opcode  : out   std_logic_vector(2 downto 0);
    d_param   : out   std_logic_vector(1 downto 0);
    d_size    : out   std_logic_vector(2 downto 0);
    d_source  : out   std_logic_vector(SOURCE_WIDTH - 1 downto 0);
    d_sink    : out   std_logic;
    d_denied  : out   std_logic;
    d_data    : out   std_logic_vector(31 downto 0);
    d_corrupt : out   std_logic;

    -- Connect gpio_i to the pad, and use gpio_oe to gate the pad driver.
    gpio_i  : in    std_logic_vector(GPIO_WIDTH - 1 downto 0);
    gpio_o  : out   std_logic_vector(GPIO_WIDTH - 1 downto 0);
    gpio_oe : out   std_logic_vector(GPIO_WIDTH - 1 downto 0)
  );
end entity peripheral_gpio_tl;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_gpio_tl is

  -- Size of the decoded window in bytes.
  constant WINDOW_SIZE : positive := 36;

  -- Byte offsets from BASE_ADDR. Each bit controls the pin with the same index.
  -- Bits above GPIO_WIDTH read zero and ignore writes.
  constant REG_MODE      : integer := 0;  -- R/W: 0 push-pull, 1 open-drain.
  constant REG_DIRECTION : integer := 4;  -- R/W: 0 input, 1 output.
  constant REG_OUTPUT    : integer := 8;  -- R/W: output latch.
  constant REG_INPUT     : integer := 12; -- R: synchronized pin levels.
  constant REG_TR_TYPE   : integer := 16; -- R/W: 0 level, 1 edge.
  constant REG_TR_LVL0   : integer := 20; -- R/W: low level or falling edge.
  constant REG_TR_LVL1   : integer := 24; -- R/W: high level or rising edge.
  constant REG_TR_STAT   : integer := 28; -- R/W1C: sticky trigger status.
  constant REG_IRQ_ENA   : integer := 32; -- R/W: interrupt output mask.

  constant RESP_OKAY   : integer := 0;
  constant RESP_SLVERR : integer := 2;
  constant RESP_DECERR : integer := 3;

  -- Bus protocol encodings.
  constant OPCODE_TL_PUT_FULL        : integer := 0;
  constant OPCODE_TL_PUT_PARTIAL     : integer := 1;
  constant OPCODE_TL_GET             : integer := 4;
  constant OPCODE_TL_ACCESS_ACK      : integer := 0;
  constant OPCODE_TL_ACCESS_ACK_DATA : integer := 1;

  -- Data word used by the bus model.

  subtype word_t is unsigned(31 downto 0);

  -- One bit per implemented GPIO pin.

  subtype pins_t is unsigned(GPIO_WIDTH - 1 downto 0);

  -- State retained between bus clock edges.

  type state_t is record
    -- Per-pin configuration, samples and interrupt state.
    mode           : pins_t;
    direction      : pins_t;
    out_latch      : pins_t;
    sync_first     : pins_t;
    sync_level     : pins_t;
    previous_level : pins_t;
    trigger_edge   : pins_t;
    trigger_low    : pins_t;
    trigger_high   : pins_t;
    pending_events : pins_t;
    irq_enable     : pins_t;

    -- Transaction state for the bus interface.
    -- Buffered TileLink D-channel response.
    d_pending : integer;
    d_op      : integer;
    d_sz      : integer;
    d_src     : integer;
    d_error   : integer;
    d_value   : word_t;
    d_bad     : integer;
  end record;

  -- Read data and error result of one access.

  type result_t is record
    -- Returned word and access status.
    data : word_t;
    err  : integer;
  end record;

  -- Convert an integer to the model word width.

  function word (
    -- Nonnegative integer operand.
    n : integer
  ) return word_t is
  begin

    return to_unsigned(n, 32);

  end function word;

  -- Shift a word left by the requested bit count.

  function shl (
    -- Input word and shift count.
    v : word_t;
    n : integer
  ) return word_t is
  begin

    return shift_left(v, n);

  end function shl;

  -- Calculate an integer power of two.

  function pow2 (
    -- Nonnegative integer operand.
    n : integer
  ) return integer is
  begin

    return to_integer(shift_left(to_unsigned(1, 32), n));

  end function pow2;

  -- Extract an unsigned field by position and width.

  function field (
    -- Input value and field parameters.
    v : word_t;
    lo : integer;
    width : integer
  ) return integer is
  begin

    return to_integer(shift_right(v, lo) and to_unsigned(pow2(width) - 1, 32));

  end function field;

  -- Extract one bit of the integer operand.

  function bitval (
    -- Integer value and zero-based bit index.
    n : integer;
    k : integer
  ) return integer is
  begin

    return to_integer(shift_right(to_unsigned(n, 32), k) and to_unsigned(1, 32));

  end function bitval;

  -- Test whether an integer bit is set.

  function has (
    -- Integer value and zero-based bit index.
    n : integer;
    k : integer
  ) return boolean is
  begin

    return bitval(n, k) = 1;

  end function has;

  -- Expand byte enables to a word mask.

  function byte_mask (
    -- Byte enables to expand.
    m : integer
  ) return word_t is

    -- Intermediate value used to compute the result.
    variable v : word_t;

  begin

    v := word(0);

    for k in 0 to 4 - 1 loop

      if has(m, k) then
        v := (v or shl(word(255), (8 * k)));
      end if;

    end loop;

    return v;

  end function byte_mask;

  -- Compute the bitwise intersection of integer masks.

  function iand (
    -- Integer masks to combine.
    a : integer;
    b : integer
  ) return integer is
  begin

    return to_integer(to_unsigned(a, 32) and to_unsigned(b, 32));

  end function iand;

  -- Compute the byte lanes addressed by a transfer.

  function lanes (
    -- Transfer address and command parameters.
    addr : word_t;
    size : integer
  ) return integer is

    -- Starting bit of the selected field.
    variable lo : integer;
    variable n  : integer;

  begin

    if ((size < 0) or (size > 2)) then
      return 0;
    end if;

    lo := field(addr, 0, 2);
    n  := pow2(size);

    if (iand(lo, (n - 1)) /= 0) then
      return 0;
    end if;

    return ((pow2(n) - 1) * pow2(lo));

  end function lanes;

  -- Convert a sampled logic level to an integer bit.

  function bit_in (
    -- Sampled logic bit.
    v : std_logic
  ) return integer is
  begin

    if v = '1' then
      return 1;
    end if;

    return 0;

  end function bit_in;

  -- Convert an integer bit to a logic level.

  function bit_out (
    -- Integer bit value.
    v : integer
  ) return std_logic is
  begin

    if v /= 0 then
      return '1';
    end if;

    return '0';

  end function bit_out;

  -- The configuration check prevents address-space wrap in the register window.

  function decode (
    -- Byte address to decode.
    addr : word_t
  ) return integer is

    -- Offset from the configured base address.
    variable delta : word_t;

  begin

    delta := addr - BASE_ADDR;

    if delta >= word(WINDOW_SIZE) then
      return -1;
    end if;

    return (to_integer(delta) / 4) * 4;

  end function decode;

  -- Test for a pending event on an enabled interrupt source.

  function irq_active (
    -- Current model state and register selection.
    s : state_t
  ) return boolean is
  begin

    return (s.pending_events and s.irq_enable) /= 0;

  end function irq_active;

  -- Read register contents without changing peripheral state.

  function peek_reg (
    -- Current model state and register selection.
    s : state_t;
    offset : integer
  ) return word_t is
  begin

    case offset is

      when REG_MODE => return resize(s.mode, word_t'length);

      when REG_DIRECTION => return resize(s.direction, word_t'length);

      when REG_OUTPUT => return resize(s.out_latch, word_t'length);

      when REG_INPUT => return resize(s.sync_level, word_t'length);

      when REG_TR_TYPE => return resize(s.trigger_edge, word_t'length);

      when REG_TR_LVL0 => return resize(s.trigger_low, word_t'length);

      when REG_TR_LVL1 => return resize(s.trigger_high, word_t'length);

      when REG_TR_STAT => return resize(s.pending_events, word_t'length);

      when REG_IRQ_ENA => return resize(s.irq_enable, word_t'length);

      when others => return word(0);

    end case;

  end function peek_reg;

  -- Apply byte enables to register writes. TR_STAT clears only written ones.

  procedure access_reg (
    -- Working copy of the model state.
    variable s : inout state_t;
    -- Transfer address and command parameters.
    addr : in word_t;
    wr   : in integer;
    data : in word_t;
    mask : in integer;
    -- Intermediate result of the conversion.
    variable result : out result_t
  ) is

    -- Local byte offset for address decoding.
    variable offset  : integer;
    variable enabled : word_t;
    variable value   : pins_t;

  begin

    result := (data => word(0), err => RESP_OKAY);
    offset := decode(addr);

    if offset < 0 then
      result.err := RESP_DECERR;
      return;
    end if;

    enabled := byte_mask(mask);

    if wr = 0 then
      result.data := peek_reg(s, offset) and enabled;
      return;
    end if;

    if mask = 0 then
      return;
    end if;

    value := resize((peek_reg(s, offset) and not enabled) or (data and enabled), GPIO_WIDTH);

    case offset is

      when REG_MODE => s.mode := value;

      when REG_DIRECTION => s.direction := value;

      when REG_OUTPUT => s.out_latch := value;

      when REG_TR_TYPE => s.trigger_edge := value;

      when REG_TR_LVL0 => s.trigger_low := value;

      when REG_TR_LVL1 => s.trigger_high := value;

      when REG_TR_STAT => s.pending_events := s.pending_events and not resize(data and enabled, GPIO_WIDTH);

      when REG_IRQ_ENA => s.irq_enable := value;

      when others => result.err := RESP_SLVERR;

    end case;

  end procedure access_reg;

  -- Sample the pad with two register stages. Compare consecutive synchronized
  -- values for edges, or test the current synchronized value for level triggers.
  -- Latch triggers regardless of IRQ_ENA. A simultaneous trigger wins over a clear.

  procedure tick_gpio (
    -- Working copy of the model state.
    variable s : inout state_t;
    -- State and pin values sampled for this update.
    current : in state_t;
    pad     : in pins_t
  ) is

    -- Address matches for the two byte lanes.
    variable low_match  : pins_t;
    variable high_match : pins_t;

  begin

    s.sync_first     := pad;
    s.sync_level     := current.sync_first;
    s.previous_level := current.sync_level;
    low_match        := not current.sync_level and (not current.trigger_edge or current.previous_level);
    high_match       := current.sync_level and (not current.trigger_edge or not current.previous_level);
    s.pending_events := s.pending_events or (current.trigger_low and low_match) or (current.trigger_high and high_match);

  end procedure tick_gpio;

  -- Construct the initial register and protocol state.

  function reset_state return state_t is

    -- Working copy of the model state.
    variable s : state_t;

  begin

    s.mode           := (others => '0');
    s.direction      := (others => '0');
    s.out_latch      := (others => '0');
    s.sync_first     := (others => '0');
    s.sync_level     := (others => '0');
    s.previous_level := (others => '0');
    s.trigger_edge   := (others => '0');
    s.trigger_low    := (others => '0');
    s.trigger_high   := (others => '0');
    s.pending_events := (others => '0');
    s.irq_enable     := (others => '0');
    s.d_pending      := 0;
    s.d_op           := 0;
    s.d_sz           := 0;
    s.d_src          := 0;
    s.d_error        := 0;
    s.d_value        := word(0);
    s.d_bad          := 0;
    return s;

  end function reset_state;

  -- Current state and candidate state for the next clock edge.
  signal q          : state_t := reset_state;
  signal next_state : state_t := reset_state;

begin

  -- Validate the complete GPIO register window.
  a_aligned_base : assert BASE_ADDR(1 downto 0) = "00"
    report "BASE_ADDR must be word aligned" severity failure;
  -- Reject an address window that would wrap around.
  a_address_window : assert BASE_ADDR <= unsigned'(x"FFFFFFFF") - word(WINDOW_SIZE - 1)
    report "GPIO register window exceeds the address space" severity failure;
  -- Limit TileLink source identifiers to the supported width.
  a_source_width : assert SOURCE_WIDTH >= 1 and SOURCE_WIDTH <= 16
    report "SOURCE_WIDTH must be between 1 and 16" severity failure;

  -- In open-drain mode, output zero drives low and output one releases the pin.
  -- Reset disables every driver, including on the synchronous-reset interface.
  gpio_o  <= std_logic_vector(q.out_latch and not q.mode) when rst = '0' else (others => '0');
  gpio_oe <= std_logic_vector(q.direction and not (q.mode and q.out_latch)) when rst = '0' else (others => '0');

  -- Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  p_next_logic : process (all)

    -- Working copy of the model state.
    variable s           : state_t;
    variable res         : result_t;
    variable mask        : integer;
    variable valid       : boolean;
    variable p_rst       : integer;
    variable p_irq       : integer;
    variable p_a_valid   : integer;
    variable p_a_ready   : integer;
    variable p_a_opcode  : integer;
    variable p_a_param   : integer;
    variable p_a_size    : integer;
    variable p_a_source  : integer;
    variable p_a_address : word_t;
    variable p_a_mask    : integer;
    variable p_a_data    : word_t;
    variable p_a_corrupt : integer;
    variable p_d_valid   : integer;
    variable p_d_ready   : integer;
    variable p_d_opcode  : integer;
    variable p_d_param   : integer;
    variable p_d_size    : integer;
    variable p_d_source  : integer;
    variable p_d_sink    : integer;
    variable p_d_denied  : integer;
    variable p_d_data    : word_t;
    variable p_d_corrupt : integer;

  begin

    p_rst       := bit_in(rst);
    p_irq       := 0;
    p_a_valid   := bit_in(a_valid);
    p_a_ready   := 0;
    p_a_opcode  := to_integer(unsigned(a_opcode));
    p_a_param   := to_integer(unsigned(a_param));
    p_a_size    := to_integer(unsigned(a_size));
    p_a_source  := to_integer(unsigned(a_source));
    p_a_address := unsigned(a_address);
    p_a_mask    := to_integer(unsigned(a_mask));
    p_a_data    := unsigned(a_data);
    p_a_corrupt := bit_in(a_corrupt);
    p_d_valid   := 0;
    p_d_ready   := bit_in(d_ready);
    p_d_opcode  := 0;
    p_d_param   := 0;
    p_d_size    := 0;
    p_d_source  := 0;
    p_d_sink    := 0;
    p_d_denied  := 0;
    p_d_data    := word(0);
    p_d_corrupt := 0;
    s           := q;
    res.data    := word(0);
    res.err     := RESP_OKAY;

    if (p_rst = 1) then
      s := reset_state;
    else
      p_irq := boolean'pos(irq_active(s));

      -- Buffer one D-channel response and keep it stable under backpressure.
      if (s.d_pending = 0) then
        p_a_ready := 1;
      end if;
      p_d_valid   := s.d_pending;
      p_d_opcode  := s.d_op;
      p_d_size    := s.d_sz;
      p_d_source  := s.d_src;
      p_d_denied  := s.d_error;
      p_d_data    := s.d_value;
      p_d_corrupt := s.d_bad;
      if ((p_d_valid = 1) and (p_d_ready = 1)) then
        s.d_pending := 0;
      end if;

      -- Check request opcode, size, alignment, byte mask, and integrity before access.
      if ((p_a_valid = 1) and (p_a_ready = 1)) then
        mask   := lanes(p_a_address, p_a_size);
        valid  := ((mask /= 0) and (p_a_param = 0) and (p_a_corrupt = 0));
        s.d_op := OPCODE_TL_ACCESS_ACK;
        if (p_a_opcode = OPCODE_TL_GET) then
          s.d_op := OPCODE_TL_ACCESS_ACK_DATA;
        end if;
        if ((p_a_opcode = OPCODE_TL_GET) or (p_a_opcode = OPCODE_TL_PUT_FULL)) then
          if (p_a_mask /= mask) then
            valid := false;
          end if;
        else
          if (p_a_opcode = OPCODE_TL_PUT_PARTIAL) then
            if (iand(p_a_mask, (15 - mask)) /= 0) then
              valid := false;
            end if;
          else
            valid := false;
          end if;
        end if;
        res.err  := RESP_SLVERR;
        res.data := word(0);
        if valid then
          if (p_a_opcode = OPCODE_TL_GET) then
            access_reg(s,
                       p_a_address,
                       0,
                       word(0),
                       mask,
                       res);
          else
            access_reg(s,
                       p_a_address,
                       1,
                       p_a_data,
                       p_a_mask,
                       res);
          end if;
        end if;

        -- Save the response and mark failed GET data as corrupt.
        s.d_pending := 1;
        s.d_sz      := p_a_size;
        s.d_src     := p_a_source;
        s.d_value   := res.data;
        s.d_error   := 0;
        s.d_bad     := 0;
        if (res.err /= RESP_OKAY) then
          s.d_error := 1;
          if (p_a_opcode = OPCODE_TL_GET) then
            s.d_bad := 1;
          end if;
        end if;
      end if;

      -- Sample GPIO inputs and latch trigger status independently of the bus.
      tick_gpio(s,
                q,
                unsigned(gpio_i));
    end if;

    -- Publish the updated state and interface outputs.
    next_state <= s;
    irq_o      <= bit_out(p_irq);
    a_ready    <= bit_out(p_a_ready);
    d_valid    <= bit_out(p_d_valid);
    d_opcode   <= std_logic_vector(to_unsigned(p_d_opcode, 3));
    d_param    <= std_logic_vector(to_unsigned(p_d_param, 2));
    d_size     <= std_logic_vector(to_unsigned(p_d_size, 3));
    d_source   <= std_logic_vector(to_unsigned(p_d_source, SOURCE_WIDTH));
    d_sink     <= bit_out(p_d_sink);
    d_denied   <= bit_out(p_d_denied);
    d_data     <= std_logic_vector(p_d_data);
    d_corrupt  <= bit_out(p_d_corrupt);

  end process p_next_logic;

  -- Commit the next state on the clock edge and apply the interface reset.
  p_registers : process (clk, rst)
  begin

    if rst = '1' then
      q <= reset_state;
    elsif rising_edge(clk) then
      q <= next_state;
    end if;

  end process p_registers;

end architecture rtl;
