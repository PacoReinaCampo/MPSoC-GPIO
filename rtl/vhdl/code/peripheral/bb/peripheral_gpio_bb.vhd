--------------------------------------------------------------------------------
--                                            __ _      _     _               --
--                                           / _(_)    | |   | |              --
--                __ _ _   _  ___  ___ _ __ | |_ _  ___| | __| |              --
--               / _` | | | |/ _ \/ _ \ '_ \|  _| |/ _ \ |/ _` |              --
--              | (_| | |_| |  __/  __/ | | | | | |  __/ | (_| |              --
--               \__, |\__,_|\___|\___|_| |_|_| |_|\___|_|\__,_|              --
--                  | |                                                       --
--                  |_|                                                       --
--                                                                            --
--                                                                            --
--              Peripheral-GPIO for MPSoC                                     --
--              General Purpose Input Output for MPSoC                        --
--              BackBone Bus Interface                                        --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2015-2025 by the author(s)
--
-- Permission is hereby granted, free of charge, to any person obtaining a copy
-- of this software and associated documentation files (the "Software"), to deal
-- in the Software without restriction, including without limitation the rights
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
-- copies of the Software, and to permit persons to whom the Software is
-- furnished to do so, subject to the following conditions:
--
-- The above copyright notice and this permission notice shall be included in
-- all copies or substantial portions of the Software.
--
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
-- THE SOFTWARE.
--
--------------------------------------------------------------------------------
-- Author(s):
--   Olivier Girard <olgirard@gmail.com>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Memory-mapped GPIO controller with a BackBone interface.

entity peripheral_gpio_bb is
  generic (
    P1_EN : std_logic := '1'; -- Enable Port 1
    P2_EN : std_logic := '1'; -- Enable Port 2
    P3_EN : std_logic := '1'; -- Enable Port 3
    P4_EN : std_logic := '1'; -- Enable Port 4
    P5_EN : std_logic := '1'; -- Enable Port 5
    P6_EN : std_logic := '1'  -- Enable Port 6
  );
  port (
    -- OUTPUTs
    irq_port1  : out   std_logic;                     -- Port 1 interrupt
    irq_port2  : out   std_logic;                     -- Port 2 interrupt
    p1_dout    : out   std_logic_vector(7 downto 0);  -- Port 1 data output
    p1_dout_en : out   std_logic_vector(7 downto 0);  -- Port 1 data output enable
    p1_sel     : out   std_logic_vector(7 downto 0);  -- Port 1 function select
    p2_dout    : out   std_logic_vector(7 downto 0);  -- Port 2 data output
    p2_dout_en : out   std_logic_vector(7 downto 0);  -- Port 2 data output enable
    p2_sel     : out   std_logic_vector(7 downto 0);  -- Port 2 function select
    p3_dout    : out   std_logic_vector(7 downto 0);  -- Port 3 data output
    p3_dout_en : out   std_logic_vector(7 downto 0);  -- Port 3 data output enable
    p3_sel     : out   std_logic_vector(7 downto 0);  -- Port 3 function select
    p4_dout    : out   std_logic_vector(7 downto 0);  -- Port 4 data output
    p4_dout_en : out   std_logic_vector(7 downto 0);  -- Port 4 data output enable
    p4_sel     : out   std_logic_vector(7 downto 0);  -- Port 4 function select
    p5_dout    : out   std_logic_vector(7 downto 0);  -- Port 5 data output
    p5_dout_en : out   std_logic_vector(7 downto 0);  -- Port 5 data output enable
    p5_sel     : out   std_logic_vector(7 downto 0);  -- Port 5 function select
    p6_dout    : out   std_logic_vector(7 downto 0);  -- Port 6 data output
    p6_dout_en : out   std_logic_vector(7 downto 0);  -- Port 6 data output enable
    p6_sel     : out   std_logic_vector(7 downto 0);  -- Port 6 function select
    per_dout   : out   std_logic_vector(15 downto 0); -- Peripheral data output
    p1dir      : out   std_logic_vector(7 downto 0);
    p1ifg      : out   std_logic_vector(7 downto 0);

    -- INPUTs
    mclk     : in    std_logic;                     -- Main system clock
    p1_din   : in    std_logic_vector(7 downto 0);  -- Port 1 data input
    p2_din   : in    std_logic_vector(7 downto 0);  -- Port 2 data input
    p3_din   : in    std_logic_vector(7 downto 0);  -- Port 3 data input
    p4_din   : in    std_logic_vector(7 downto 0);  -- Port 4 data input
    p5_din   : in    std_logic_vector(7 downto 0);  -- Port 5 data input
    p6_din   : in    std_logic_vector(7 downto 0);  -- Port 6 data input
    per_addr : in    std_logic_vector(13 downto 0); -- Peripheral address
    per_din  : in    std_logic_vector(15 downto 0); -- Peripheral data input
    per_en   : in    std_logic;                     -- Peripheral enable (high active)
    per_we   : in    std_logic_vector(1 downto 0);  -- Peripheral write enable (high active)
    puc_rst  : in    std_logic                      -- Main system reset
  );
end entity peripheral_gpio_bb;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_gpio_bb is

  ------------------------------------------------------------------------------
  -- Constants & Types
  ------------------------------------------------------------------------------

  -- Register decode base and address dimensions.
  constant BASE_ADDR : std_logic_vector(14 downto 0) := (others => '0');
  constant DEC_WD    : integer                       := 6;
  constant DEC_SZ    : integer                       := 64;
  constant NUM_PORTS : integer                       := 6;

  -- Per-port enables in ascending physical port order.
  constant P_EN : std_logic_vector(0 to NUM_PORTS - 1) := ( 0 => P1_EN, 1 => P2_EN, 2 => P3_EN, 3 => P4_EN, 4 => P5_EN, 5 => P6_EN);

  -- Register offsets for six GPIO ports.

  type addr_arr6_t is array (0 to NUM_PORTS - 1) of unsigned(DEC_WD - 1 downto 0);

  -- Register offsets for the two interrupt ports.

  type addr_arr2_t is array (0 to 1) of unsigned(DEC_WD - 1 downto 0);

  -- Register bytes for six GPIO ports.

  type byte_arr6_t is array (0 to NUM_PORTS - 1) of std_logic_vector(7 downto 0);

  -- Register bytes for the two interrupt ports.

  type byte_arr2_t is array (0 to 1) of std_logic_vector(7 downto 0);

  -- Two samples for each bit of an input port.

  type sync_port_t is array (0 to 7) of std_logic_vector(1 downto 0);

  -- Sample histories for six GPIO ports.

  type sync_arr6_t is array (0 to NUM_PORTS - 1) of sync_port_t;

  -- Readback words for six GPIO ports.

  type word_arr6_t is array (0 to NUM_PORTS - 1) of std_logic_vector(15 downto 0);

  -- Readback words for the two interrupt ports.

  type word_arr2_t is array (0 to 1) of std_logic_vector(15 downto 0);

  -- Byte register offsets (matching Verilog P1..P6 map)
  constant P_IN_ADR  : addr_arr6_t := ( 0 => to_unsigned(16#20#, DEC_WD), 1 => to_unsigned(16#28#, DEC_WD), 2 => to_unsigned(16#18#, DEC_WD), 3 => to_unsigned(16#1C#, DEC_WD), 4 => to_unsigned(16#30#, DEC_WD), 5 => to_unsigned(16#34#, DEC_WD));
  constant P_OUT_ADR : addr_arr6_t := ( 0 => to_unsigned(16#21#, DEC_WD), 1 => to_unsigned(16#29#, DEC_WD), 2 => to_unsigned(16#19#, DEC_WD), 3 => to_unsigned(16#1D#, DEC_WD), 4 => to_unsigned(16#31#, DEC_WD), 5 => to_unsigned(16#35#, DEC_WD));
  constant P_DIR_ADR : addr_arr6_t := ( 0 => to_unsigned(16#22#, DEC_WD), 1 => to_unsigned(16#2A#, DEC_WD), 2 => to_unsigned(16#1A#, DEC_WD), 3 => to_unsigned(16#1E#, DEC_WD), 4 => to_unsigned(16#32#, DEC_WD), 5 => to_unsigned(16#36#, DEC_WD));
  constant P_SEL_ADR : addr_arr6_t := ( 0 => to_unsigned(16#26#, DEC_WD), 1 => to_unsigned(16#2E#, DEC_WD), 2 => to_unsigned(16#1B#, DEC_WD), 3 => to_unsigned(16#1F#, DEC_WD), 4 => to_unsigned(16#33#, DEC_WD), 5 => to_unsigned(16#37#, DEC_WD));
  constant P_IFG_ADR : addr_arr2_t := ( 0 => to_unsigned(16#23#, DEC_WD), 1 => to_unsigned(16#2B#, DEC_WD));
  constant P_IES_ADR : addr_arr2_t := ( 0 => to_unsigned(16#24#, DEC_WD), 1 => to_unsigned(16#2C#, DEC_WD));
  constant P_IE_ADR  : addr_arr2_t := ( 0 => to_unsigned(16#25#, DEC_WD), 1 => to_unsigned(16#2D#, DEC_WD));

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------

  -- Pin samples indexed by port.
  signal p_din : byte_arr6_t;

  -- Local address decode and byte access strobes.
  signal reg_sel      : std_logic;
  signal reg_addr     : unsigned(DEC_WD - 1 downto 0);
  signal reg_dec      : std_logic_vector(DEC_SZ - 1 downto 0);
  signal reg_lo_write : std_logic;
  signal reg_hi_write : std_logic;
  signal reg_read     : std_logic;
  signal reg_hi_wr    : std_logic_vector(DEC_SZ - 1 downto 0);
  signal reg_lo_wr    : std_logic_vector(DEC_SZ - 1 downto 0);
  signal reg_rd       : std_logic_vector(DEC_SZ - 1 downto 0);

  -- Input sampling stages and per-port state.
  signal data_sync : sync_arr6_t;
  signal p_in      : byte_arr6_t;
  signal p_out     : byte_arr6_t;
  signal p_dir     : byte_arr6_t;
  signal p_sel     : byte_arr6_t;
  signal p_ifg     : byte_arr2_t;
  signal p_ies     : byte_arr2_t;
  signal p_ie      : byte_arr2_t;

  -- Previous samples and interrupt edge detection.
  signal p_in_dly  : byte_arr2_t;
  signal p_in_re   : byte_arr2_t;
  signal p_in_fe   : byte_arr2_t;
  signal p_ifg_set : byte_arr2_t;
  signal irq_port  : std_logic_vector(1 downto 0);

  -- Per-port register readback words.
  signal p_in_rd  : word_arr6_t;
  signal p_out_rd : word_arr6_t;
  signal p_dir_rd : word_arr6_t;
  signal p_sel_rd : word_arr6_t;
  signal p_ifg_rd : word_arr2_t;
  signal p_ies_rd : word_arr2_t;
  signal p_ie_rd  : word_arr2_t;

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  -- Replicate an enable across an eight-bit mask.

  function mask8 (
    -- Byte-wide mask enable.
    en : std_logic
  ) return std_logic_vector is
  begin

    if en = '1' then
      return x"FF";
    else
      return x"00";
    end if;

  end function mask8;

  -- Place a selected byte in the appropriate read lane.

  function rd_word (
    -- Register byte, read enable and lane selector.
    reg_val : std_logic_vector(7 downto 0);
    rd_en   : std_logic;
    adr_lsb : std_logic
  ) return std_logic_vector is

    -- Working result for the selected operation.
    variable res : std_logic_vector(15 downto 0) := (others => '0');

  begin

    if rd_en = '1' then
      if adr_lsb = '1' then
        res(15 downto 8) := reg_val;
      else
        res(7 downto 0) := reg_val;
      end if;
    end if;

    return res;

  end function rd_word;

begin

  -- Port input mapping
  p_din(0) <= p1_din;
  p_din(1) <= p2_din;
  p_din(2) <= p3_din;
  p_din(3) <= p4_din;
  p_din(4) <= p5_din;
  p_din(5) <= p6_din;

  ------------------------------------------------------------------------------
  -- 1) REGISTER DECODER
  ------------------------------------------------------------------------------

  reg_sel  <= per_en when per_addr(13 downto DEC_WD - 1) = BASE_ADDR(14 downto DEC_WD) else '0';
  reg_addr <= unsigned('0' & per_addr(DEC_WD - 2 downto 0));

  -- Decode register offsets into individual selects.
  p_decode : process (reg_addr)

    -- Decoded register selection.
    variable dec_v : std_logic_vector(DEC_SZ - 1 downto 0);

  begin

    dec_v := (others => '0');

    for i in 0 to NUM_PORTS - 1 loop

      if P_EN(i) = '1' then
        if reg_addr = shift_right(P_IN_ADR(i), 1) then
          dec_v(to_integer(P_IN_ADR(i))) := '1';
        end if;
        if reg_addr = shift_right(P_OUT_ADR(i), 1) then
          dec_v(to_integer(P_OUT_ADR(i))) := '1';
        end if;
        if reg_addr = shift_right(P_DIR_ADR(i), 1) then
          dec_v(to_integer(P_DIR_ADR(i))) := '1';
        end if;
        if reg_addr = shift_right(P_SEL_ADR(i), 1) then
          dec_v(to_integer(P_SEL_ADR(i))) := '1';
        end if;
      end if;

    end loop;

    for i in 0 to 1 loop

      if P_EN(i) = '1' then
        if reg_addr = shift_right(P_IFG_ADR(i), 1) then
          dec_v(to_integer(P_IFG_ADR(i))) := '1';
        end if;
        if reg_addr = shift_right(P_IES_ADR(i), 1) then
          dec_v(to_integer(P_IES_ADR(i))) := '1';
        end if;
        if reg_addr = shift_right(P_IE_ADR(i), 1) then
          dec_v(to_integer(P_IE_ADR(i))) := '1';
        end if;
      end if;

    end loop;

    reg_dec <= dec_v;

  end process p_decode;

  reg_lo_write <= per_we(0) and reg_sel;
  reg_hi_write <= per_we(1) and reg_sel;
  reg_read     <= (not (per_we(0) or per_we(1))) and reg_sel;

  reg_hi_wr <= reg_dec when reg_hi_write = '1' else (others => '0');
  reg_lo_wr <= reg_dec when reg_lo_write = '1' else (others => '0');
  reg_rd    <= reg_dec when reg_read = '1' else (others => '0');

  ------------------------------------------------------------------------------
  -- 2) REGISTERS (Ports 1..6)
  ------------------------------------------------------------------------------

  -- Replicate the register logic for each GPIO port.

  gen_ports : for i in 0 to NUM_PORTS - 1 generate
    -- Port register write strobes and next values.
    signal pout_wr  : std_logic;
    signal pout_nxt : std_logic_vector(7 downto 0);
    signal pdir_wr  : std_logic;
    signal pdir_nxt : std_logic_vector(7 downto 0);
    signal psel_wr  : std_logic;
    signal psel_nxt : std_logic_vector(7 downto 0);

  begin
    -- 2-stage input synchronizer per bit

    gen_sync : for j in 0 to 7 generate
      -- Sample each external input through two stages.
      p_sync : process (mclk, puc_rst)
      begin

        if puc_rst = '1' then
          data_sync(i)(j) <= "00";
        elsif rising_edge(mclk) then
          data_sync(i)(j) <= data_sync(i)(j)(0) & (p_din(i)(j) and P_EN(i));
        end if;

      end process p_sync;

      p_in(i)(j) <= data_sync(i)(j)(1);
    end generate gen_sync;

    -- POUT
    pout_wr  <= reg_hi_wr(to_integer(P_OUT_ADR(i))) when P_OUT_ADR(i)(0) = '1' else
                reg_lo_wr(to_integer(P_OUT_ADR(i)));
    pout_nxt <= per_din(15 downto 8) when P_OUT_ADR(i)(0) = '1' else per_din(7 downto 0);

    -- Latch output values written to this port.
    p_pout : process (mclk, puc_rst)
    begin

      if puc_rst = '1' then
        p_out(i) <= x"00";
      elsif rising_edge(mclk) then
        if pout_wr = '1' then
          p_out(i) <= pout_nxt and mask8(P_EN(i));
        end if;
      end if;

    end process p_pout;

    -- PDIR
    pdir_wr  <= reg_hi_wr(to_integer(P_DIR_ADR(i))) when P_DIR_ADR(i)(0) = '1' else
                reg_lo_wr(to_integer(P_DIR_ADR(i)));
    pdir_nxt <= per_din(15 downto 8) when P_DIR_ADR(i)(0) = '1' else per_din(7 downto 0);

    -- Store pin directions for this port.
    p_pdir : process (mclk, puc_rst)
    begin

      if puc_rst = '1' then
        p_dir(i) <= x"00";
      elsif rising_edge(mclk) then
        if pdir_wr = '1' then
          p_dir(i) <= pdir_nxt and mask8(P_EN(i));
        end if;
      end if;

    end process p_pdir;

    -- PSEL
    psel_wr  <= reg_hi_wr(to_integer(P_SEL_ADR(i))) when P_SEL_ADR(i)(0) = '1' else
                reg_lo_wr(to_integer(P_SEL_ADR(i)));
    psel_nxt <= per_din(15 downto 8) when P_SEL_ADR(i)(0) = '1' else per_din(7 downto 0);

    -- Store alternate function selection for each pin.
    p_psel : process (mclk, puc_rst)
    begin

      if puc_rst = '1' then
        p_sel(i) <= x"00";
      elsif rising_edge(mclk) then
        if psel_wr = '1' then
          p_sel(i) <= psel_nxt and mask8(P_EN(i));
        end if;
      end if;

    end process p_psel;

    -- Read words
    p_in_rd(i)  <= rd_word(p_in(i),  reg_rd(to_integer(P_IN_ADR(i))),  P_IN_ADR(i)(0));
    p_out_rd(i) <= rd_word(p_out(i), reg_rd(to_integer(P_OUT_ADR(i))), P_OUT_ADR(i)(0));
    p_dir_rd(i) <= rd_word(p_dir(i), reg_rd(to_integer(P_DIR_ADR(i))), P_DIR_ADR(i)(0));
    p_sel_rd(i) <= rd_word(p_sel(i), reg_rd(to_integer(P_SEL_ADR(i))), P_SEL_ADR(i)(0));
  end generate gen_ports;

  ------------------------------------------------------------------------------
  -- 3) INTERRUPT REGISTERS & LOGIC (Ports 1 & 2)
  ------------------------------------------------------------------------------

  -- Provide interrupt logic for the two interrupt-capable ports.

  gen_irq_ports : for i in 0 to 1 generate
    -- Interrupt register write strobes and next values.
    signal pifg_wr  : std_logic;
    signal pifg_nxt : std_logic_vector(7 downto 0);
    signal pies_wr  : std_logic;
    signal pies_nxt : std_logic_vector(7 downto 0);
    signal pie_wr   : std_logic;
    signal pie_nxt  : std_logic_vector(7 downto 0);

  begin
    -- PIFG
    pifg_wr  <= reg_hi_wr(to_integer(P_IFG_ADR(i))) when P_IFG_ADR(i)(0) = '1' else
                reg_lo_wr(to_integer(P_IFG_ADR(i)));
    pifg_nxt <= per_din(15 downto 8) when P_IFG_ADR(i)(0) = '1' else per_din(7 downto 0);

    -- Capture and update per-pin interrupt flags.
    p_pifg : process (mclk, puc_rst)
    begin

      if puc_rst = '1' then
        p_ifg(i) <= x"00";
      elsif rising_edge(mclk) then
        if pifg_wr = '1' then
          p_ifg(i) <= (pifg_nxt or p_ifg_set(i)) and mask8(P_EN(i));
        else
          p_ifg(i) <= (p_ifg(i) or p_ifg_set(i)) and mask8(P_EN(i));
        end if;
      end if;

    end process p_pifg;

    -- PIES
    pies_wr  <= reg_hi_wr(to_integer(P_IES_ADR(i))) when P_IES_ADR(i)(0) = '1' else
                reg_lo_wr(to_integer(P_IES_ADR(i)));
    pies_nxt <= per_din(15 downto 8) when P_IES_ADR(i)(0) = '1' else per_din(7 downto 0);

    -- Select the active interrupt edge for each pin.
    p_pies : process (mclk, puc_rst)
    begin

      if puc_rst = '1' then
        p_ies(i) <= x"00";
      elsif rising_edge(mclk) then
        if pies_wr = '1' then
          p_ies(i) <= pies_nxt and mask8(P_EN(i));
        end if;
      end if;

    end process p_pies;

    -- PIE
    pie_wr  <= reg_hi_wr(to_integer(P_IE_ADR(i))) when P_IE_ADR(i)(0) = '1' else
               reg_lo_wr(to_integer(P_IE_ADR(i)));
    pie_nxt <= per_din(15 downto 8) when P_IE_ADR(i)(0) = '1' else per_din(7 downto 0);

    -- Store interrupt enables for the selected pins.
    p_pie : process (mclk, puc_rst)
    begin

      if puc_rst = '1' then
        p_ie(i) <= x"00";
      elsif rising_edge(mclk) then
        if pie_wr = '1' then
          p_ie(i) <= pie_nxt and mask8(P_EN(i));
        end if;
      end if;

    end process p_pie;

    -- Edge detection
    p_dly : process (mclk, puc_rst)
    begin

      if puc_rst = '1' then
        p_in_dly(i) <= x"00";
      elsif rising_edge(mclk) then
        p_in_dly(i) <= p_in(i) and mask8(P_EN(i));
      end if;

    end process p_dly;

    p_in_re(i) <= p_in(i) and not p_in_dly(i);
    p_in_fe(i) <= (not p_in(i)) and p_in_dly(i);

    -- Select the configured edge to set the interrupt flag.
    p_select_irq_edge : process (p_in_re, p_in_fe, p_ies)

      -- Selected edge or level trigger condition.
      variable sel_edge : std_logic_vector(7 downto 0);

    begin

      for j in 0 to 7 loop

        if p_ies(i)(j) = '1' then
          sel_edge(j) := p_in_fe(i)(j);
        else
          sel_edge(j) := p_in_re(i)(j);
        end if;

      end loop;

      p_ifg_set(i) <= sel_edge and mask8(P_EN(i));

    end process p_select_irq_edge;

    irq_port(i) <= ((p_ie(i)(0) and p_ifg(i)(0)) or
                    (p_ie(i)(1) and p_ifg(i)(1)) or
                    (p_ie(i)(2) and p_ifg(i)(2)) or
                    (p_ie(i)(3) and p_ifg(i)(3)) or
                    (p_ie(i)(4) and p_ifg(i)(4)) or
                    (p_ie(i)(5) and p_ifg(i)(5)) or
                    (p_ie(i)(6) and p_ifg(i)(6)) or
                    (p_ie(i)(7) and p_ifg(i)(7))) and P_EN(i);

    -- Read words
    p_ifg_rd(i) <= rd_word(p_ifg(i), reg_rd(to_integer(P_IFG_ADR(i))), P_IFG_ADR(i)(0));
    p_ies_rd(i) <= rd_word(p_ies(i), reg_rd(to_integer(P_IES_ADR(i))), P_IES_ADR(i)(0));
    p_ie_rd(i)  <= rd_word(p_ie(i),  reg_rd(to_integer(P_IE_ADR(i))),  P_IE_ADR(i)(0));
  end generate gen_irq_ports;

  ------------------------------------------------------------------------------
  -- 4) DATA OUTPUT & PORT ASSIGNMENTS
  ------------------------------------------------------------------------------

  -- Combine the selected bytes for bus readback.
  p_dout_mux : process (p_in_rd, p_out_rd, p_dir_rd, p_sel_rd, p_ifg_rd, p_ies_rd, p_ie_rd)

    -- Working result for the selected operation.
    variable res : std_logic_vector(15 downto 0);

  begin

    res := (others => '0');

    for i in 0 to NUM_PORTS - 1 loop

      res := res or p_in_rd(i) or p_out_rd(i) or p_dir_rd(i) or p_sel_rd(i);

    end loop;

    for i in 0 to 1 loop

      res := res or p_ifg_rd(i) or p_ies_rd(i) or p_ie_rd(i);

    end loop;

    per_dout <= res;

  end process p_dout_mux;

  irq_port1 <= irq_port(0);
  irq_port2 <= irq_port(1);

  p1_dout <= p_out(0);
  p2_dout <= p_out(1);
  p3_dout <= p_out(2);
  p4_dout <= p_out(3);
  p5_dout <= p_out(4);
  p6_dout <= p_out(5);

  p1_dout_en <= p_dir(0);
  p2_dout_en <= p_dir(1);
  p3_dout_en <= p_dir(2);
  p4_dout_en <= p_dir(3);
  p5_dout_en <= p_dir(4);
  p6_dout_en <= p_dir(5);

  p1_sel <= p_sel(0);
  p2_sel <= p_sel(1);
  p3_sel <= p_sel(2);
  p4_sel <= p_sel(3);
  p5_sel <= p_sel(4);
  p6_sel <= p_sel(5);

  p1dir <= p_dir(0);
  p1ifg <= p_ifg(0);

end architecture rtl;
