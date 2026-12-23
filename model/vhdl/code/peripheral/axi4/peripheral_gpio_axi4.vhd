-- Register-mapped GPIO reference model for AXI4.
-- The pad input is sampled in the bus clock domain.

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Memory-mapped GPIO controller with an AXI4 interface.

entity peripheral_gpio_axi4 is
  generic (
    -- Number of GPIO pins and address mapping options.
    GPIO_WIDTH : positive              := 32;
    ID_WIDTH   : integer               := 4;
    BASE_ADDR  : unsigned(31 downto 0) := x"00000000"
  );
  port (
    -- AXI4 clock, active-low reset and bus signals.
    aclk    : in    std_logic;
    aresetn : in    std_logic;

    -- Level interrupt from enabled trigger status bits.
    irq_o : out   std_logic;

    -- AXI4 write address channel (AW).
    awid     : in    std_logic_vector(ID_WIDTH - 1 downto 0);
    awaddr   : in    std_logic_vector(31 downto 0);
    awlen    : in    std_logic_vector(7 downto 0);
    awsize   : in    std_logic_vector(2 downto 0);
    awburst  : in    std_logic_vector(1 downto 0);
    awlock   : in    std_logic;
    awcache  : in    std_logic_vector(3 downto 0);
    awprot   : in    std_logic_vector(2 downto 0);
    awqos    : in    std_logic_vector(3 downto 0);
    awregion : in    std_logic_vector(3 downto 0);
    awvalid  : in    std_logic;
    awready  : out   std_logic;

    -- AXI4 write data channel (W).
    wdata  : in    std_logic_vector(31 downto 0);
    wstrb  : in    std_logic_vector(3 downto 0);
    wlast  : in    std_logic;
    wvalid : in    std_logic;
    wready : out   std_logic;

    -- AXI4 write response channel (B).
    bid    : out   std_logic_vector(ID_WIDTH - 1 downto 0);
    bresp  : out   std_logic_vector(1 downto 0);
    bvalid : out   std_logic;
    bready : in    std_logic;

    -- AXI4 read address channel (AR).
    arid     : in    std_logic_vector(ID_WIDTH - 1 downto 0);
    araddr   : in    std_logic_vector(31 downto 0);
    arlen    : in    std_logic_vector(7 downto 0);
    arsize   : in    std_logic_vector(2 downto 0);
    arburst  : in    std_logic_vector(1 downto 0);
    arlock   : in    std_logic;
    arcache  : in    std_logic_vector(3 downto 0);
    arprot   : in    std_logic_vector(2 downto 0);
    arqos    : in    std_logic_vector(3 downto 0);
    arregion : in    std_logic_vector(3 downto 0);
    arvalid  : in    std_logic;
    arready  : out   std_logic;

    -- AXI4 read data channel (R).
    rid    : out   std_logic_vector(ID_WIDTH - 1 downto 0);
    rdata  : out   std_logic_vector(31 downto 0);
    rresp  : out   std_logic_vector(1 downto 0);
    rlast  : out   std_logic;
    rvalid : out   std_logic;
    rready : in    std_logic;

    -- Connect gpio_i to the pad, and use gpio_oe to gate the pad driver.
    gpio_i  : in    std_logic_vector(GPIO_WIDTH - 1 downto 0);
    gpio_o  : out   std_logic_vector(GPIO_WIDTH - 1 downto 0);
    gpio_oe : out   std_logic_vector(GPIO_WIDTH - 1 downto 0)
  );
end entity peripheral_gpio_axi4;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_gpio_axi4 is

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
  constant AXI_FIXED : integer := 0;
  constant AXI_INCR  : integer := 1;
  constant AXI_WRAP  : integer := 2;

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
    -- AXI4 write burst address, beat counters, ID, and accumulated response.
    aw_active  : integer;
    aw_address : word_t;
    aw_count   : integer;
    aw_left    : integer;
    aw_size    : integer;
    aw_burst   : integer;
    aw_ident   : integer;
    aw_error   : integer;
    aw_bad     : integer;

    -- Buffered AXI4 write-data beat and byte strobes.
    w_pending : integer;
    w_value   : word_t;
    w_mask    : integer;
    w_last    : integer;

    -- Buffered AXI4 write response.
    b_pending : integer;
    b_ident   : integer;
    b_error   : integer;

    -- AXI4 read burst address, beat counters, and ID.
    ar_active  : integer;
    ar_address : word_t;
    ar_count   : integer;
    ar_left    : integer;
    ar_size    : integer;
    ar_burst   : integer;
    ar_ident   : integer;
    ar_bad     : integer;

    -- Buffered AXI4 read response beat.
    r_pending : integer;
    r_value   : word_t;
    r_ident   : integer;
    r_error   : integer;
    r_last    : integer;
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

  -- Check the burst parameters accepted by the model.

  function burst_ok (
    -- Transfer address and command parameters.
    addr : word_t;
    count : integer;
    size : integer;
    burst : integer;
    lock_bit : integer
  ) return boolean is

    -- Address increment and burst alignment.
    variable step : integer;
    variable low  : integer;

  begin

    if ((lanes(addr, size) = 0) or (lock_bit /= 0) or (burst > 2)) then
      return false;
    end if;

    step := pow2(size);
    low  := field(addr, 0, 12);

    if (burst = AXI_FIXED) then
      return ((count <= 16) and ((low + step) <= 4096));
    end if;

    if (burst = AXI_INCR) then
      return ((low + (count * step)) <= 4096);
    end if;

    return ((count = 2) or (count = 4) or (count = 8) or (count = 16));

  end function burst_ok;

  -- Calculate the address of the next burst beat.

  function burst_next (
    -- Transfer address and command parameters.
    addr : word_t;
    count : integer;
    size : integer;
    burst : integer
  ) return word_t is

    -- Address increment and burst alignment.
    variable step : integer;
    variable span : integer;

  begin

    if ((burst = AXI_FIXED) or (size > 2)) then
      return addr;
    end if;

    step := pow2(size);
    span := (count * step);

    if ((burst = AXI_WRAP) and (span > 0)) then
      if (iand(field(addr, 0, 12), (span - 1)) = (span - step)) then
        return (addr - word((span - step)));
      end if;
    end if;

    return (addr + word(step));

  end function burst_next;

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
    s.aw_active      := 0;
    s.aw_address     := word(0);
    s.aw_count       := 0;
    s.aw_left        := 0;
    s.aw_size        := 0;
    s.aw_burst       := 0;
    s.aw_ident       := 0;
    s.aw_error       := 0;
    s.aw_bad         := 0;
    s.w_pending      := 0;
    s.w_value        := word(0);
    s.w_mask         := 0;
    s.w_last         := 0;
    s.b_pending      := 0;
    s.b_ident        := 0;
    s.b_error        := 0;
    s.ar_active      := 0;
    s.ar_address     := word(0);
    s.ar_count       := 0;
    s.ar_left        := 0;
    s.ar_size        := 0;
    s.ar_burst       := 0;
    s.ar_ident       := 0;
    s.ar_bad         := 0;
    s.r_pending      := 0;
    s.r_value        := word(0);
    s.r_ident        := 0;
    s.r_error        := 0;
    s.r_last         := 0;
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
  -- Limit transaction identifiers to the supported width.
  a_id_width : assert ID_WIDTH >= 1 and ID_WIDTH <= 16
    report "ID_WIDTH must be between 1 and 16" severity failure;

  -- In open-drain mode, output zero drives low and output one releases the pin.
  -- Reset disables every driver, including on the synchronous-reset interface.
  gpio_o  <= std_logic_vector(q.out_latch and not q.mode) when aresetn = '1' else (others => '0');
  gpio_oe <= std_logic_vector(q.direction and not (q.mode and q.out_latch)) when aresetn = '1' else (others => '0');

  -- Drive bus and interrupt outputs and compute the next state from the current clock cycle.
  p_next_logic : process (all)

    -- Working copy of the model state.
    variable s          : state_t;
    variable res        : result_t;
    variable expected   : integer;
    variable mask       : integer;
    variable p_aresetn  : integer;
    variable p_irq      : integer;
    variable p_awid     : integer;
    variable p_awaddr   : word_t;
    variable p_awlen    : integer;
    variable p_awsize   : integer;
    variable p_awburst  : integer;
    variable p_awlock   : integer;
    variable p_awcache  : integer;
    variable p_awprot   : integer;
    variable p_awqos    : integer;
    variable p_awregion : integer;
    variable p_awvalid  : integer;
    variable p_awready  : integer;
    variable p_wdata    : word_t;
    variable p_wstrb    : integer;
    variable p_wlast    : integer;
    variable p_wvalid   : integer;
    variable p_wready   : integer;
    variable p_bid      : integer;
    variable p_bresp    : integer;
    variable p_bvalid   : integer;
    variable p_bready   : integer;
    variable p_arid     : integer;
    variable p_araddr   : word_t;
    variable p_arlen    : integer;
    variable p_arsize   : integer;
    variable p_arburst  : integer;
    variable p_arlock   : integer;
    variable p_arcache  : integer;
    variable p_arprot   : integer;
    variable p_arqos    : integer;
    variable p_arregion : integer;
    variable p_arvalid  : integer;
    variable p_arready  : integer;
    variable p_rid      : integer;
    variable p_rdata    : word_t;
    variable p_rresp    : integer;
    variable p_rlast    : integer;
    variable p_rvalid   : integer;
    variable p_rready   : integer;

  begin

    p_aresetn  := bit_in(aresetn);
    p_irq      := 0;
    p_awid     := to_integer(unsigned(awid));
    p_awaddr   := unsigned(awaddr);
    p_awlen    := to_integer(unsigned(awlen));
    p_awsize   := to_integer(unsigned(awsize));
    p_awburst  := to_integer(unsigned(awburst));
    p_awlock   := bit_in(awlock);
    p_awcache  := to_integer(unsigned(awcache));
    p_awprot   := to_integer(unsigned(awprot));
    p_awqos    := to_integer(unsigned(awqos));
    p_awregion := to_integer(unsigned(awregion));
    p_awvalid  := bit_in(awvalid);
    p_awready  := 0;
    p_wdata    := unsigned(wdata);
    p_wstrb    := to_integer(unsigned(wstrb));
    p_wlast    := bit_in(wlast);
    p_wvalid   := bit_in(wvalid);
    p_wready   := 0;
    p_bid      := 0;
    p_bresp    := 0;
    p_bvalid   := 0;
    p_bready   := bit_in(bready);
    p_arid     := to_integer(unsigned(arid));
    p_araddr   := unsigned(araddr);
    p_arlen    := to_integer(unsigned(arlen));
    p_arsize   := to_integer(unsigned(arsize));
    p_arburst  := to_integer(unsigned(arburst));
    p_arlock   := bit_in(arlock);
    p_arcache  := to_integer(unsigned(arcache));
    p_arprot   := to_integer(unsigned(arprot));
    p_arqos    := to_integer(unsigned(arqos));
    p_arregion := to_integer(unsigned(arregion));
    p_arvalid  := bit_in(arvalid);
    p_arready  := 0;
    p_rid      := 0;
    p_rdata    := word(0);
    p_rresp    := 0;
    p_rlast    := 0;
    p_rvalid   := 0;
    p_rready   := bit_in(rready);
    s          := q;
    res.data   := word(0);
    res.err    := RESP_OKAY;

    if (p_aresetn = 0) then
      s := reset_state;
    else
      p_irq := boolean'pos(irq_active(s));

      -- Independent address and data buffers feed a register port that gives writes priority.
      -- The model accepts cache, protection, QoS, and region attributes as sideband inputs.
      if ((s.aw_active = 0) and (s.b_pending = 0)) then
        p_awready := 1;
      end if;
      if ((s.w_pending = 0) and (s.b_pending = 0)) then
        p_wready := 1;
      end if;
      if ((s.ar_active = 0) and (s.r_pending = 0)) then
        p_arready := 1;
      end if;

      -- Hold B and R responses until their respective handshakes.
      p_bvalid := s.b_pending;
      p_bid    := s.b_ident;
      p_bresp  := s.b_error;
      p_rvalid := s.r_pending;
      p_rid    := s.r_ident;
      p_rdata  := s.r_value;
      p_rresp  := s.r_error;
      p_rlast  := s.r_last;
      if ((p_bvalid = 1) and (p_bready = 1)) then
        s.b_pending := 0;
      end if;
      if ((p_rvalid = 1) and (p_rready = 1)) then
        s.r_pending := 0;
      end if;

      -- Capture independent AW, W, and AR handshakes.
      if ((p_awready = 1) and (p_awvalid = 1)) then
        s.aw_active  := 1;
        s.aw_address := p_awaddr;
        s.aw_count   := (p_awlen + 1);
        s.aw_left    := s.aw_count;
        s.aw_size    := p_awsize;
        s.aw_burst   := p_awburst;
        s.aw_ident   := p_awid;
        s.aw_error   := RESP_OKAY;
        s.aw_bad     := 0;
        if (not burst_ok(p_awaddr, s.aw_count, p_awsize, p_awburst, p_awlock)) then
          s.aw_bad   := 1;
          s.aw_error := RESP_SLVERR;
        end if;
      end if;
      if ((p_wready = 1) and (p_wvalid = 1)) then
        s.w_pending := 1;
        s.w_value   := p_wdata;
        s.w_mask    := p_wstrb;
        s.w_last    := p_wlast;
      end if;
      if ((p_arready = 1) and (p_arvalid = 1)) then
        s.ar_active  := 1;
        s.ar_address := p_araddr;
        s.ar_count   := (p_arlen + 1);
        s.ar_left    := s.ar_count;
        s.ar_size    := p_arsize;
        s.ar_burst   := p_arburst;
        s.ar_ident   := p_arid;
        s.ar_bad     := 0;
        if (not burst_ok(p_araddr, s.ar_count, p_arsize, p_arburst, p_arlock)) then
          s.ar_bad := 1;
        end if;
      end if;

      -- Service one write beat, checking WLAST and byte strobes before register access.
      if ((s.aw_active = 1) and (s.w_pending = 1)) then
        expected := 0;
        if (s.aw_left = 1) then
          expected := 1;
        end if;
        mask := lanes(s.aw_address, s.aw_size);
        if ((s.w_last /= expected) or (iand(s.w_mask, (15 - mask)) /= 0)) then
          if (s.aw_error < RESP_SLVERR) then
            s.aw_error := RESP_SLVERR;
          end if;
        else
          if (s.aw_bad = 0) then
            access_reg(s,
                       s.aw_address,
                       1,
                       s.w_value,
                       s.w_mask,
                       res);
            if (res.err > s.aw_error) then
              s.aw_error := res.err;
            end if;
          end if;
        end if;
        s.w_pending := 0;
        s.aw_left   := (s.aw_left - 1);
        if ((expected = 1) or (s.w_last = 1)) then
          s.b_pending := 1;
          s.b_ident   := s.aw_ident;
          s.b_error   := s.aw_error;
          s.aw_active := 0;
        else
          s.aw_address := burst_next(s.aw_address, s.aw_count, s.aw_size, s.aw_burst);
        end if;
      else
        -- Fill a free R response slot when the register port is available.
        if ((s.ar_active = 1) and (s.r_pending = 0)) then
          s.r_value := word(0);
          s.r_error := RESP_SLVERR;
          if (s.ar_bad = 0) then
            access_reg(s,
                       s.ar_address,
                       0,
                       word(0),
                       lanes(s.ar_address,
                              s.ar_size),
                       res);
            s.r_value := res.data;
            s.r_error := res.err;
          end if;
          s.r_ident   := s.ar_ident;
          s.r_pending := 1;
          s.r_last    := 0;
          s.ar_left   := (s.ar_left - 1);
          if (s.ar_left = 0) then
            s.r_last    := 1;
            s.ar_active := 0;
          else
            s.ar_address := burst_next(s.ar_address, s.ar_count, s.ar_size, s.ar_burst);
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
    awready    <= bit_out(p_awready);
    wready     <= bit_out(p_wready);
    bid        <= std_logic_vector(to_unsigned(p_bid, ID_WIDTH));
    bresp      <= std_logic_vector(to_unsigned(p_bresp, 2));
    bvalid     <= bit_out(p_bvalid);
    arready    <= bit_out(p_arready);
    rid        <= std_logic_vector(to_unsigned(p_rid, ID_WIDTH));
    rdata      <= std_logic_vector(p_rdata);
    rresp      <= std_logic_vector(to_unsigned(p_rresp, 2));
    rlast      <= bit_out(p_rlast);
    rvalid     <= bit_out(p_rvalid);

  end process p_next_logic;

  -- Commit the next state on the clock edge and apply the interface reset.
  p_registers : process (aclk, aresetn)
  begin

    if aresetn = '0' then
      q <= reset_state;
    elsif rising_edge(aclk) then
      q <= next_state;
    end if;

  end process p_registers;

end architecture rtl;
