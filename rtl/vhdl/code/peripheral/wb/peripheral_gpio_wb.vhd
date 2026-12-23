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
--              WishBone Bus Interface                                        --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2018-2025 by the author(s)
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
--   Damjan Lampret <lampret@opencores.org>
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;

-- Memory-mapped GPIO controller with a Wishbone interface.

entity peripheral_gpio_wb is
  generic (
    -- Wishbone interface dimensions in bits.
    WB_DATA_WIDTH         : integer := 32;
    WB_ADDR_WIDTH         : integer := 8;
    GPIO_WIDTH            : integer := 32;
    USE_IO_PAD_CLK        : string  := "DISABLED";
    REGISTER_GPIO_OUTPUTS : string  := "DISABLED";
    REGISTER_GPIO_INPUTS  : string  := "DISABLED"
  );
  port (
    -- WISHBONE Interface
    wb_clk_i  : in    std_logic;                                    -- Bus clock
    wb_rst_i  : in    std_logic;                                    -- Bus reset
    wb_cyc_i  : in    std_logic;                                    -- cycle valid input
    wb_adr_i  : in    std_logic_vector(WB_ADDR_WIDTH - 1 downto 0); -- address bus inputs
    wb_dat_i  : in    std_logic_vector(WB_DATA_WIDTH - 1 downto 0); -- input data bus
    wb_sel_i  : in    std_logic_vector(3 downto 0);                 -- byte select inputs
    wb_we_i   : in    std_logic;                                    -- indicates write transfer
    wb_stb_i  : in    std_logic;                                    -- strobe input
    wb_dat_o  : out   std_logic_vector(WB_DATA_WIDTH - 1 downto 0); -- output data bus
    wb_ack_o  : out   std_logic;                                    -- normal termination
    wb_err_o  : out   std_logic;                                    -- termination w/ error
    wb_inta_o : out   std_logic;                                    -- Interrupt request output

    -- Auxiliary Inputs Interface
    aux_i : in    std_logic_vector(GPIO_WIDTH - 1 downto 0); -- Auxiliary inputs

    -- External GPIO Interface
    ext_pad_i   : in    std_logic_vector(GPIO_WIDTH - 1 downto 0); -- GPIO Inputs
    ext_pad_o   : out   std_logic_vector(GPIO_WIDTH - 1 downto 0); -- GPIO Outputs
    ext_padoe_o : out   std_logic_vector(GPIO_WIDTH - 1 downto 0)  -- GPIO output drivers enables
  );
end entity peripheral_gpio_wb;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_gpio_wb is

  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  -- Access policy and register decode options.
  constant GPIO_STRICT_32BIT_ACCESS : boolean := true;
  constant GPIO_FULL_DECODE         : boolean := false;

  -- WISHBONE address bits used for decoding of GPIO registers
  constant GPIO_ADDRHH : integer := 7;
  constant GPIO_ADDRHL : integer := 6;
  constant GPIO_ADDRLH : integer := 1;
  constant GPIO_ADDRLL : integer := 0;
  constant GPIO_OFS_HI : integer := GPIO_ADDRHL - 1;               -- Default value 5
  constant GPIO_OFS_LO : integer := GPIO_ADDRLH + 1;               -- Default value 2
  constant GPIO_OFS_W  : integer := GPIO_OFS_HI - GPIO_OFS_LO + 1; -- Default value 4

  -- Implemented register flags (matching Verilog `ifdef configuration)
  constant HAS_RGPIO_IN    : boolean := true;
  constant HAS_RGPIO_OUT   : boolean := true;
  constant HAS_RGPIO_OE    : boolean := true;
  constant HAS_RGPIO_INTE  : boolean := true;
  constant HAS_RGPIO_PTRIG : boolean := true;
  constant HAS_RGPIO_AUX   : boolean := true;
  constant HAS_RGPIO_CTRL  : boolean := true;
  constant HAS_RGPIO_INTS  : boolean := true;
  constant HAS_RGPIO_ECLK  : boolean := false;
  constant HAS_RGPIO_NEC   : boolean := false;

  -- Addresses of GPIO registers (offset bits [5:2])
  constant GPIO_RGPIO_IN    : std_logic_vector(GPIO_OFS_W - 1 downto 0) := x"0"; -- Byte offset 0x00
  constant GPIO_RGPIO_OUT   : std_logic_vector(GPIO_OFS_W - 1 downto 0) := x"1"; -- Byte offset 0x04
  constant GPIO_RGPIO_OE    : std_logic_vector(GPIO_OFS_W - 1 downto 0) := x"2"; -- Byte offset 0x08
  constant GPIO_RGPIO_INTE  : std_logic_vector(GPIO_OFS_W - 1 downto 0) := x"3"; -- Byte offset 0x0c
  constant GPIO_RGPIO_PTRIG : std_logic_vector(GPIO_OFS_W - 1 downto 0) := x"4"; -- Byte offset 0x10
  constant GPIO_RGPIO_AUX   : std_logic_vector(GPIO_OFS_W - 1 downto 0) := x"5"; -- Byte offset 0x14
  constant GPIO_RGPIO_CTRL  : std_logic_vector(GPIO_OFS_W - 1 downto 0) := x"6"; -- Byte offset 0x18
  constant GPIO_RGPIO_INTS  : std_logic_vector(GPIO_OFS_W - 1 downto 0) := x"7"; -- Byte offset 0x1c

  -- RGPIO_CTRL bits
  constant GPIO_RGPIO_CTRL_INTE : integer := 0;
  constant GPIO_RGPIO_CTRL_INTS : integer := 1;

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------

  -- Wishbone GPIO register bank.
  signal rgpio_in    : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal rgpio_out   : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal rgpio_oe    : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal rgpio_inte  : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal rgpio_ptrig : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal rgpio_aux   : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal rgpio_ctrl  : std_logic_vector(1 downto 0);
  signal rgpio_ints  : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal rgpio_eclk  : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal rgpio_nec   : std_logic_vector(GPIO_WIDTH - 1 downto 0);

  -- Pad input sampling and output selection.
  signal ext_pad_s : std_logic_vector(GPIO_WIDTH - 1 downto 0);

  -- Decoded register selects for Wishbone accesses.
  signal rgpio_out_sel   : std_logic;
  signal rgpio_oe_sel    : std_logic;
  signal rgpio_inte_sel  : std_logic;
  signal rgpio_ptrig_sel : std_logic;
  signal rgpio_aux_sel   : std_logic;
  signal rgpio_ctrl_sel  : std_logic;
  signal rgpio_ints_sel  : std_logic;
  signal full_decoding   : std_logic;
  signal in_muxed        : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal wb_ack          : std_logic;
  signal wb_err          : std_logic;
  signal wb_inta         : std_logic;
  signal wb_dat          : std_logic_vector(WB_DATA_WIDTH - 1 downto 0);
  signal wb_ack_s        : std_logic;
  signal wb_err_s        : std_logic;
  signal wb_inta_s       : std_logic;
  signal wb_dat_s        : std_logic_vector(WB_DATA_WIDTH - 1 downto 0);

  -- Pin drive data and sampling stages.
  signal out_pad      : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal sync         : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal ext_pad_sync : std_logic_vector(GPIO_WIDTH - 1 downto 0);
  signal ext_pad_g    : std_logic_vector(GPIO_WIDTH - 1 downto 0);

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  -- Reduce the input vector to a single OR result.

  function reduce_or (
    -- Sampled logic bit.
    v : std_logic_vector
  ) return std_logic is

    -- Accumulator for the vector reduction.
    variable r : std_logic := '0';

  begin

    for i in v'range loop

      r := r or v(i);

    end loop;

    return r;

  end function reduce_or;

  -- Convert a Boolean condition to a logic level.

  function to_stdlogic (
    -- Boolean condition to convert.
    input : boolean
  ) return std_logic is
  begin

    if input then
      return '1';
    else
      return '0';
    end if;

  end function to_stdlogic;

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  -- WB Acknowledge
  wb_ack <= wb_cyc_i and wb_stb_i and not wb_err_s;

  -- Register the Wishbone acknowledgement.
  p_wb_ack : process (wb_clk_i, wb_rst_i)
  begin

    if wb_rst_i = '1' then
      wb_ack_s <= '0';
    elsif rising_edge(wb_clk_i) then
      wb_ack_s <= wb_ack and not wb_ack_s and not wb_err;
    end if;

  end process p_wb_ack;

  wb_ack_o <= wb_ack_s;

  -- WB Error

  gen_strict_err : if gen_strict_err_enabled : GPIO_STRICT_32BIT_ACCESS generate
    wb_err <= wb_cyc_i and wb_stb_i and (not full_decoding or to_stdlogic(wb_sel_i /= "1111"));
  else gen_strict_err_disabled : generate
    wb_err <= wb_cyc_i and wb_stb_i and not full_decoding;
  end generate gen_strict_err;

  -- Register the Wishbone error response.
  p_wb_err : process (wb_clk_i, wb_rst_i)
  begin

    if wb_rst_i = '1' then
      wb_err_s <= '0';
    elsif rising_edge(wb_clk_i) then
      wb_err_s <= wb_err and not wb_err_s;
    end if;

  end process p_wb_err;

  wb_err_o <= wb_err_s;

  -- Full address decoder

  gen_full_dec : if gen_full_dec_enabled : GPIO_FULL_DECODE generate
    full_decoding <= to_stdlogic(wb_adr_i(GPIO_ADDRHH downto GPIO_ADDRHL) = (GPIO_ADDRHH downto GPIO_ADDRHL => '0')) and
                     to_stdlogic(wb_adr_i(GPIO_ADDRLH downto GPIO_ADDRLL) = (GPIO_ADDRLH downto GPIO_ADDRLL => '0'));
  else gen_full_dec_disabled : generate
    full_decoding <= '1';
  end generate gen_full_dec;

  -- GPIO registers address decoder (bits [5:2])
  rgpio_out_sel   <= wb_cyc_i and wb_stb_i and
                     to_stdlogic(wb_adr_i(GPIO_OFS_HI downto GPIO_OFS_LO) = GPIO_RGPIO_OUT)   and full_decoding;
  rgpio_oe_sel    <= wb_cyc_i and wb_stb_i and
                     to_stdlogic(wb_adr_i(GPIO_OFS_HI downto GPIO_OFS_LO) = GPIO_RGPIO_OE)    and full_decoding;
  rgpio_inte_sel  <= wb_cyc_i and wb_stb_i and
                     to_stdlogic(wb_adr_i(GPIO_OFS_HI downto GPIO_OFS_LO) = GPIO_RGPIO_INTE)  and full_decoding;
  rgpio_ptrig_sel <= wb_cyc_i and wb_stb_i and
                     to_stdlogic(wb_adr_i(GPIO_OFS_HI downto GPIO_OFS_LO) = GPIO_RGPIO_PTRIG) and full_decoding;
  rgpio_aux_sel   <= wb_cyc_i and wb_stb_i and
                     to_stdlogic(wb_adr_i(GPIO_OFS_HI downto GPIO_OFS_LO) = GPIO_RGPIO_AUX)   and full_decoding;
  rgpio_ctrl_sel  <= wb_cyc_i and wb_stb_i and
                     to_stdlogic(wb_adr_i(GPIO_OFS_HI downto GPIO_OFS_LO) = GPIO_RGPIO_CTRL)  and full_decoding;
  rgpio_ints_sel  <= wb_cyc_i and wb_stb_i and
                     to_stdlogic(wb_adr_i(GPIO_OFS_HI downto GPIO_OFS_LO) = GPIO_RGPIO_INTS)  and full_decoding;

  -- Unimplemented optional registers (matching Verilog defaults)
  rgpio_eclk <= (others => '0');
  rgpio_nec  <= (others => '0');

  -- Write to RGPIO_CTRL or update of RGPIO_CTRL[INTS] bit

  gen_ctrl : if gen_ctrl_enabled : HAS_RGPIO_CTRL generate
    -- Update interrupt control and status.
    p_ctrl : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        rgpio_ctrl <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        if rgpio_ctrl_sel = '1' and wb_we_i = '1' then
          rgpio_ctrl <= wb_dat_i(1 downto 0);
        elsif rgpio_ctrl(GPIO_RGPIO_CTRL_INTE) = '1' then
          rgpio_ctrl(GPIO_RGPIO_CTRL_INTS) <= rgpio_ctrl(GPIO_RGPIO_CTRL_INTS) or wb_inta_s;
        end if;
      end if;

    end process p_ctrl;

  else gen_ctrl_disabled : generate
    rgpio_ctrl <= "01";
  end generate gen_ctrl;

  -- Write to RGPIO_OUT

  gen_out : if gen_out_enabled : HAS_RGPIO_OUT generate
    -- Store the requested output levels.
    p_out : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        rgpio_out <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        if rgpio_out_sel = '1' and wb_we_i = '1' then
          if GPIO_STRICT_32BIT_ACCESS then
            rgpio_out <= wb_dat_i(GPIO_WIDTH - 1 downto 0);
          else
            if wb_sel_i(3) = '1' and GPIO_WIDTH > 24 then
              rgpio_out(GPIO_WIDTH - 1 downto 24) <= wb_dat_i(GPIO_WIDTH - 1 downto 24);
            end if;
            if wb_sel_i(2) = '1' and GPIO_WIDTH > 16 then
              rgpio_out(23 downto 16) <= wb_dat_i(23 downto 16);
            end if;
            if wb_sel_i(1) = '1' and GPIO_WIDTH > 8 then
              rgpio_out(15 downto 8) <= wb_dat_i(15 downto 8);
            end if;
            if wb_sel_i(0) = '1' then
              rgpio_out(7 downto 0) <= wb_dat_i(7 downto 0);
            end if;
          end if;
        end if;
      end if;

    end process p_out;

  else gen_out_disabled : generate
    rgpio_out <= (others => '0');
  end generate gen_out;

  -- Write to RGPIO_OE

  gen_oe : if gen_oe_enabled : HAS_RGPIO_OE generate
    -- Store output driver enables.
    p_oe : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        rgpio_oe <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        if rgpio_oe_sel = '1' and wb_we_i = '1' then
          if GPIO_STRICT_32BIT_ACCESS then
            rgpio_oe <= wb_dat_i(GPIO_WIDTH - 1 downto 0);
          else
            if wb_sel_i(3) = '1' and GPIO_WIDTH > 24 then
              rgpio_oe(GPIO_WIDTH - 1 downto 24) <= wb_dat_i(GPIO_WIDTH - 1 downto 24);
            end if;
            if wb_sel_i(2) = '1' and GPIO_WIDTH > 16 then
              rgpio_oe(23 downto 16) <= wb_dat_i(23 downto 16);
            end if;
            if wb_sel_i(1) = '1' and GPIO_WIDTH > 8 then
              rgpio_oe(15 downto 8) <= wb_dat_i(15 downto 8);
            end if;
            if wb_sel_i(0) = '1' then
              rgpio_oe(7 downto 0) <= wb_dat_i(7 downto 0);
            end if;
          end if;
        end if;
      end if;

    end process p_oe;

  else gen_oe_disabled : generate
    rgpio_oe <= (others => '0');
  end generate gen_oe;

  -- Write to RGPIO_INTE

  gen_inte : if gen_inte_enabled : HAS_RGPIO_INTE generate
    -- Store the interrupt enable mask.
    p_inte : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        rgpio_inte <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        if rgpio_inte_sel = '1' and wb_we_i = '1' then
          if GPIO_STRICT_32BIT_ACCESS then
            rgpio_inte <= wb_dat_i(GPIO_WIDTH - 1 downto 0);
          else
            if wb_sel_i(3) = '1' and GPIO_WIDTH > 24 then
              rgpio_inte(GPIO_WIDTH - 1 downto 24) <= wb_dat_i(GPIO_WIDTH - 1 downto 24);
            end if;
            if wb_sel_i(2) = '1' and GPIO_WIDTH > 16 then
              rgpio_inte(23 downto 16) <= wb_dat_i(23 downto 16);
            end if;
            if wb_sel_i(1) = '1' and GPIO_WIDTH > 8 then
              rgpio_inte(15 downto 8) <= wb_dat_i(15 downto 8);
            end if;
            if wb_sel_i(0) = '1' then
              rgpio_inte(7 downto 0) <= wb_dat_i(7 downto 0);
            end if;
          end if;
        end if;
      end if;

    end process p_inte;

  else gen_inte_disabled : generate
    rgpio_inte <= (others => '0');
  end generate gen_inte;

  -- Write to RGPIO_PTRIG

  gen_ptrig : if gen_ptrig_enabled : HAS_RGPIO_PTRIG generate
    -- Store the trigger polarity for each interrupt.
    p_ptrig : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        rgpio_ptrig <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        if rgpio_ptrig_sel = '1' and wb_we_i = '1' then
          if GPIO_STRICT_32BIT_ACCESS then
            rgpio_ptrig <= wb_dat_i(GPIO_WIDTH - 1 downto 0);
          else
            if wb_sel_i(3) = '1' and GPIO_WIDTH > 24 then
              rgpio_ptrig(GPIO_WIDTH - 1 downto 24) <= wb_dat_i(GPIO_WIDTH - 1 downto 24);
            end if;
            if wb_sel_i(2) = '1' and GPIO_WIDTH > 16 then
              rgpio_ptrig(23 downto 16) <= wb_dat_i(23 downto 16);
            end if;
            if wb_sel_i(1) = '1' and GPIO_WIDTH > 8 then
              rgpio_ptrig(15 downto 8) <= wb_dat_i(15 downto 8);
            end if;
            if wb_sel_i(0) = '1' then
              rgpio_ptrig(7 downto 0) <= wb_dat_i(7 downto 0);
            end if;
          end if;
        end if;
      end if;

    end process p_ptrig;

  else gen_ptrig_disabled : generate
    rgpio_ptrig <= (others => '0');
  end generate gen_ptrig;

  -- Write to RGPIO_AUX

  gen_aux : if gen_aux_enabled : HAS_RGPIO_AUX generate
    -- Store the alternate pin function selection.
    p_aux : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        rgpio_aux <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        if rgpio_aux_sel = '1' and wb_we_i = '1' then
          if GPIO_STRICT_32BIT_ACCESS then
            rgpio_aux <= wb_dat_i(GPIO_WIDTH - 1 downto 0);
          else
            if wb_sel_i(3) = '1' and GPIO_WIDTH > 24 then
              rgpio_aux(GPIO_WIDTH - 1 downto 24) <= wb_dat_i(GPIO_WIDTH - 1 downto 24);
            end if;
            if wb_sel_i(2) = '1' and GPIO_WIDTH > 16 then
              rgpio_aux(23 downto 16) <= wb_dat_i(23 downto 16);
            end if;
            if wb_sel_i(1) = '1' and GPIO_WIDTH > 8 then
              rgpio_aux(15 downto 8) <= wb_dat_i(15 downto 8);
            end if;
            if wb_sel_i(0) = '1' then
              rgpio_aux(7 downto 0) <= wb_dat_i(7 downto 0);
            end if;
          end if;
        end if;
      end if;

    end process p_aux;

  else gen_aux_disabled : generate
    rgpio_aux <= (others => '0');
  end generate gen_aux;

  -- Optional input synchronizer

  gen_reg_inputs : if gen_reg_inputs_enabled : REGISTER_GPIO_INPUTS = "ENABLED" generate
    -- Synchronize external inputs to the bus clock.
    p_sync_in : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        sync         <= (others => '0');
        ext_pad_sync <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        sync         <= ext_pad_i;
        ext_pad_sync <= sync;
      end if;

    end process p_sync_in;

    ext_pad_s <= ext_pad_sync;
  else gen_reg_inputs_disabled : generate
    ext_pad_s <= ext_pad_i;
  end generate gen_reg_inputs;

  -- Latch into RGPIO_IN

  gen_in : if gen_in_enabled : HAS_RGPIO_IN generate
    -- Capture external input levels for readback.
    p_in : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        rgpio_in <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        rgpio_in <= in_muxed;
      end if;

    end process p_in;

  else gen_in_disabled : generate
    rgpio_in <= in_muxed;
  end generate gen_in;

  in_muxed <= ext_pad_s;

  -- Mux all registers when doing a read of GPIO registers
  p_read_mux : process (wb_adr_i, rgpio_in, rgpio_out, rgpio_oe, rgpio_inte,
                        rgpio_ptrig, rgpio_aux, rgpio_ctrl, rgpio_ints)

    -- Address offset for lane selection.
    variable ofs : std_logic_vector(GPIO_OFS_W - 1 downto 0);

  begin

    ofs    := wb_adr_i(GPIO_OFS_HI downto GPIO_OFS_LO);
    wb_dat <= (others => '0');

    case ofs is

      when GPIO_RGPIO_OUT =>

        wb_dat(GPIO_WIDTH - 1 downto 0) <= rgpio_out;

      when GPIO_RGPIO_OE =>

        wb_dat(GPIO_WIDTH - 1 downto 0) <= rgpio_oe;

      when GPIO_RGPIO_INTE =>

        wb_dat(GPIO_WIDTH - 1 downto 0) <= rgpio_inte;

      when GPIO_RGPIO_PTRIG =>

        wb_dat(GPIO_WIDTH - 1 downto 0) <= rgpio_ptrig;

      when GPIO_RGPIO_AUX =>

        wb_dat(GPIO_WIDTH - 1 downto 0) <= rgpio_aux;

      when GPIO_RGPIO_CTRL =>

        wb_dat(1 downto 0) <= rgpio_ctrl;

      when GPIO_RGPIO_INTS =>

        wb_dat(GPIO_WIDTH - 1 downto 0) <= rgpio_ints;

      when others =>

        wb_dat(GPIO_WIDTH - 1 downto 0) <= rgpio_in;

    end case;

  end process p_read_mux;

  -- Capture read data for the Wishbone response.
  p_wb_dat : process (wb_clk_i, wb_rst_i)
  begin

    if wb_rst_i = '1' then
      wb_dat_s <= (others => '0');
    elsif rising_edge(wb_clk_i) then
      wb_dat_s <= wb_dat;
    end if;

  end process p_wb_dat;

  wb_dat_o <= wb_dat_s;

  -- RGPIO_INTS

  gen_ints : if gen_ints_enabled : HAS_RGPIO_INTS generate
    -- Update pending interrupt status.
    p_ints : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        rgpio_ints <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        if rgpio_ints_sel = '1' and wb_we_i = '1' then
          rgpio_ints <= wb_dat_i(GPIO_WIDTH - 1 downto 0);
        elsif rgpio_ctrl(GPIO_RGPIO_CTRL_INTE) = '1' then
          rgpio_ints <= rgpio_ints or (((in_muxed xor rgpio_in) and not (in_muxed xor rgpio_ptrig)) and rgpio_inte);
        end if;
      end if;

    end process p_ints;

  else gen_ints_disabled : generate
    rgpio_ints <= (others => '0');
  end generate gen_ints;

  -- Generate interrupt request
  wb_inta <= rgpio_ctrl(GPIO_RGPIO_CTRL_INTE) when reduce_or(rgpio_ints) = '1' else '0';

  -- Register the interrupt request for the bus.
  p_wb_inta : process (wb_clk_i, wb_rst_i)
  begin

    if wb_rst_i = '1' then
      wb_inta_s <= '0';
    elsif rising_edge(wb_clk_i) then
      wb_inta_s <= wb_inta;
    end if;

  end process p_wb_inta;

  wb_inta_o <= wb_inta_s;

  -- Output enables are RGPIO_OE bits
  ext_padoe_o <= rgpio_oe;

  -- Generate GPIO outputs
  out_pad <= (rgpio_out and not rgpio_aux) or (aux_i and rgpio_aux);

  -- Optional registration of GPIO outputs

  gen_reg_outputs : if gen_reg_outputs_enabled : REGISTER_GPIO_OUTPUTS = "ENABLED" generate
    -- Register the selected values at the pad outputs.
    p_reg_out : process (wb_clk_i, wb_rst_i)
    begin

      if wb_rst_i = '1' then
        ext_pad_g <= (others => '0');
      elsif rising_edge(wb_clk_i) then
        ext_pad_g <= out_pad;
      end if;

    end process p_reg_out;

  else gen_reg_outputs_disabled : generate
    ext_pad_g <= out_pad;
  end generate gen_reg_outputs;

  ext_pad_o <= ext_pad_g;

end architecture rtl;
