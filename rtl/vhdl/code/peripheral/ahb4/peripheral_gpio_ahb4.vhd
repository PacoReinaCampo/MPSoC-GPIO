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
--              AMBA4 AHB-Lite Bus Interface                                  --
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
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_ahb4_pkg.all;

-- Memory-mapped GPIO controller with an AHB4 interface.

entity peripheral_gpio_ahb4 is
  generic (
    -- AHB4 interface dimensions in bits.
    HADDR_SIZE : integer := 32;
    HDATA_SIZE : integer := 32
  );
  port (
    -- AHB-Lite Slave Interface
    hresetn   : in    std_logic;
    hclk      : in    std_logic;
    hsel      : in    std_logic;
    haddr     : in    std_logic_vector(HADDR_SIZE - 1 downto 0);
    hwdata    : in    std_logic_vector(HDATA_SIZE - 1 downto 0);
    hrdata    : out   std_logic_vector(HDATA_SIZE - 1 downto 0);
    hwrite    : in    std_logic;
    hsize     : in    std_logic_vector(2 downto 0);
    hburst    : in    std_logic_vector(2 downto 0);
    hprot     : in    std_logic_vector(3 downto 0);
    htrans    : in    std_logic_vector(1 downto 0);
    hmastlock : in    std_logic;
    hreadyout : out   std_logic;
    hready    : in    std_logic;
    hresp     : out   std_logic;

    -- Interrupt output for enabled GPIO events.
    irq_o : out   std_logic;

    -- External GPIO Interface
    gpio_i  : in    std_logic_vector(HDATA_SIZE - 1 downto 0);
    gpio_o  : out   std_logic_vector(HDATA_SIZE - 1 downto 0);
    gpio_oe : out   std_logic_vector(HDATA_SIZE - 1 downto 0)
  );
end entity peripheral_gpio_ahb4;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_gpio_ahb4 is

  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  -- Register indices for GPIO control, samples and triggers.
  constant REG_MODE      : unsigned(3 downto 0) := "0000"; -- Byte offset 0x00
  constant REG_DIRECTION : unsigned(3 downto 0) := "0001"; -- Byte offset 0x04
  constant REG_OUTPUT    : unsigned(3 downto 0) := "0010"; -- Byte offset 0x08
  constant REG_INPUT     : unsigned(3 downto 0) := "0011"; -- Byte offset 0x0C
  constant REG_TR_TYPE   : unsigned(3 downto 0) := "0100"; -- Byte offset 0x10
  constant REG_TR_LVL0   : unsigned(3 downto 0) := "0101"; -- Byte offset 0x14
  constant REG_TR_LVL1   : unsigned(3 downto 0) := "0110"; -- Byte offset 0x18
  constant REG_TR_STAT   : unsigned(3 downto 0) := "0111"; -- Byte offset 0x1C
  constant REG_IRQ_ENA   : unsigned(3 downto 0) := "1000"; -- Byte offset 0x20

  -- Number of input sampling stages.
  constant INPUT_STAGES : integer := 2;
  constant STRB_SIZE    : integer := HDATA_SIZE / 8;

  -- Pipeline of input samples from the GPIO pins.

  type input_stage_t is array (0 to INPUT_STAGES - 1) of std_logic_vector(HDATA_SIZE - 1 downto 0);

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------

  -- Latched address phase for the following data phase.
  signal ahb_active_q : std_logic;
  signal ahb_write_q  : std_logic;
  signal ahb_addr_q   : std_logic_vector(HADDR_SIZE - 1 downto 0);
  signal ahb_size_q   : std_logic_vector(2 downto 0);
  signal ahb_err_q    : std_logic;

  -- GPIO configuration, sampled inputs and interrupt registers.
  signal mode_reg    : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal dir_reg     : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal out_reg     : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal in_reg      : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal tr_type_reg : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal tr_lvl0_reg : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal tr_lvl1_reg : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal tr_stat_reg : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal irq_ena_reg : std_logic_vector(HDATA_SIZE - 1 downto 0);

  -- Input history and trigger detection signals.
  signal tr_in_dly_reg       : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal tr_rising_edge_reg  : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal tr_falling_edge_reg : std_logic_vector(HDATA_SIZE - 1 downto 0);
  signal tr_status           : std_logic_vector(HDATA_SIZE - 1 downto 0);

  -- Pipeline of sampled GPIO inputs.
  signal input_regs : input_stage_t;

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  -- Decode the transfer size and address into byte enables.

  function calc_be (
    -- Transfer size and byte address.
    size_i : std_logic_vector(2 downto 0);
    addr_i : std_logic_vector(HADDR_SIZE - 1 downto 0)
  ) return std_logic_vector is

    -- Initial byte mask before address alignment.
    variable base_be : unsigned(STRB_SIZE - 1 downto 0);

  begin

    case size_i is

      when HSIZE_BYTE =>

        base_be := to_unsigned(1, STRB_SIZE);

      when HSIZE_HWORD =>

        base_be := to_unsigned(3, STRB_SIZE);

      when others =>

        base_be := (others => '1');

    end case;

    if STRB_SIZE >= 4 then
      return std_logic_vector(shift_left(base_be, to_integer(unsigned(addr_i(1 downto 0)))));
    else
      return std_logic_vector(base_be);
    end if;

  end function calc_be;

  -- Merge the enabled bytes into the original word.

  function apply_be (
    -- Previous value, write payload and byte selection.
    orig_val : std_logic_vector(HDATA_SIZE - 1 downto 0);
    new_val  : std_logic_vector(HDATA_SIZE - 1 downto 0);
    be_i     : std_logic_vector(STRB_SIZE - 1 downto 0)
  ) return std_logic_vector is

    -- Working result for the selected operation.
    variable res : std_logic_vector(HDATA_SIZE - 1 downto 0);

  begin

    res := orig_val;

    for idx in 0 to STRB_SIZE - 1 loop

      if be_i(idx) = '1' then
        res(idx * 8 + 7 downto idx * 8) := new_val(idx * 8 + 7 downto idx * 8);
      end if;

    end loop;

    return res;

  end function apply_be;

  -- Clear selected status bits where write data contains ones.

  function apply_w1c (
    -- Previous value, write payload and byte selection.
    orig_val : std_logic_vector(HDATA_SIZE - 1 downto 0);
    new_val  : std_logic_vector(HDATA_SIZE - 1 downto 0);
    be_i     : std_logic_vector(STRB_SIZE - 1 downto 0)
  ) return std_logic_vector is

    -- Working result for the selected operation.
    variable res : std_logic_vector(HDATA_SIZE - 1 downto 0);

  begin

    res := orig_val;

    for idx in 0 to STRB_SIZE - 1 loop

      if be_i(idx) = '1' then
        res(idx * 8 + 7 downto idx * 8) := orig_val(idx * 8 + 7 downto idx * 8) and not new_val(idx * 8 + 7 downto idx * 8);
      end if;

    end loop;

    return res;

  end function apply_w1c;

  -- Determine whether any bit in the vector is set.

  function or_reduce_slv (
    -- Sampled logic bit.
    v : std_logic_vector
  ) return std_logic is

    -- Accumulator for the vector reduction.
    variable r : std_logic := '0';

  begin

    for idx in v'range loop

      r := r or v(idx);

    end loop;

    return r;

  end function or_reduce_slv;

begin

  ------------------------------------------------------------------------------
  -- Module Body
  ------------------------------------------------------------------------------

  -- AHB4-Lite Slave FSM & Register File
  p_ahb : process (hclk, hresetn)

    -- Upper address bits required for the local register window.
    constant ZERO_HI : std_logic_vector(HADDR_SIZE - 1 downto 6) := (others => '0');

    -- Address acceptance, register selection and byte strobes.
    variable addr_req_v   : boolean;
    variable addr_oob_v   : boolean;
    variable reg_idx_in_v : unsigned(3 downto 0);
    variable reg_idx_q_v  : unsigned(3 downto 0);
    variable be_v         : std_logic_vector(STRB_SIZE - 1 downto 0);

  begin

    if hresetn = '0' then
      ahb_active_q <= '0';
      ahb_write_q  <= '0';
      ahb_addr_q   <= (others => '0');
      ahb_size_q   <= HSIZE_WORD;
      ahb_err_q    <= '0';
      hreadyout    <= '1';
      hresp        <= HRESP_OKAY;
      hrdata       <= (others => '0');

      mode_reg    <= (others => '0');
      dir_reg     <= (others => '0');
      out_reg     <= (others => '0');
      tr_type_reg <= (others => '0');
      tr_lvl0_reg <= (others => '0');
      tr_lvl1_reg <= (others => '0');
      tr_stat_reg <= (others => '0');
      irq_ena_reg <= (others => '0');
    elsif rising_edge(hclk) then
      tr_stat_reg <= tr_stat_reg or tr_status;

      addr_req_v   := (hsel = '1' and hready = '1' and (htrans = HTRANS_NONSEQ or htrans = HTRANS_SEQ));
      reg_idx_in_v := unsigned(haddr(5 downto 2));
      reg_idx_q_v  := unsigned(ahb_addr_q(5 downto 2));
      addr_oob_v   := (haddr(HADDR_SIZE - 1 downto 6) /= ZERO_HI) or (reg_idx_in_v > REG_IRQ_ENA);
      be_v         := calc_be(ahb_size_q, ahb_addr_q);

      if ahb_err_q = '1' then
        ahb_err_q    <= '0';
        hreadyout    <= '1';
        hresp        <= HRESP_ERROR;
        ahb_active_q <= '0';
      else
        -- Complete previous data phase if it was a valid write
        if ahb_active_q = '1' and ahb_write_q = '1' and hready = '1' then

          case reg_idx_q_v is

            when REG_MODE => mode_reg <= apply_be(mode_reg, hwdata, be_v);

            when REG_DIRECTION => dir_reg <= apply_be(dir_reg, hwdata, be_v);

            when REG_OUTPUT |
                 REG_INPUT => out_reg <= apply_be(out_reg, hwdata, be_v);

            when REG_TR_TYPE => tr_type_reg <= apply_be(tr_type_reg, hwdata, be_v);

            when REG_TR_LVL0 => tr_lvl0_reg <= apply_be(tr_lvl0_reg, hwdata, be_v);

            when REG_TR_LVL1 => tr_lvl1_reg <= apply_be(tr_lvl1_reg, hwdata, be_v);

            when REG_TR_STAT => tr_stat_reg <= apply_w1c(tr_stat_reg, hwdata, be_v) or tr_status;

            when REG_IRQ_ENA => irq_ena_reg <= apply_be(irq_ena_reg, hwdata, be_v);

            when others => null;

          end case;

        end if;

        -- Capture next address phase
        if addr_req_v then
          if addr_oob_v then
            ahb_err_q    <= '1';
            hreadyout    <= '0';
            hresp        <= HRESP_ERROR;
            ahb_active_q <= '0';
            hrdata       <= (others => '0');
          else
            hreadyout    <= '1';
            hresp        <= HRESP_OKAY;
            ahb_active_q <= '1';
            ahb_write_q  <= hwrite;
            ahb_addr_q   <= haddr;
            ahb_size_q   <= hsize;

            if hwrite = '0' then
              if ahb_active_q = '1' and ahb_write_q = '1' and hready = '1' and
                 reg_idx_q_v = reg_idx_in_v and reg_idx_in_v /= REG_INPUT then

                case reg_idx_in_v is

                  when REG_MODE => hrdata <= apply_be(mode_reg, hwdata, be_v);

                  when REG_DIRECTION => hrdata <= apply_be(dir_reg, hwdata, be_v);

                  when REG_OUTPUT => hrdata <= apply_be(out_reg, hwdata, be_v);

                  when REG_TR_TYPE => hrdata <= apply_be(tr_type_reg, hwdata, be_v);

                  when REG_TR_LVL0 => hrdata <= apply_be(tr_lvl0_reg, hwdata, be_v);

                  when REG_TR_LVL1 => hrdata <= apply_be(tr_lvl1_reg, hwdata, be_v);

                  when REG_TR_STAT => hrdata <= apply_w1c(tr_stat_reg, hwdata, be_v) or tr_status;

                  when REG_IRQ_ENA => hrdata <= apply_be(irq_ena_reg, hwdata, be_v);

                  when others => hrdata <= (others => '0');

                end case;

              else

                case reg_idx_in_v is

                  when REG_MODE => hrdata <= mode_reg;

                  when REG_DIRECTION => hrdata <= dir_reg;

                  when REG_OUTPUT => hrdata <= out_reg;

                  when REG_INPUT => hrdata <= in_reg;

                  when REG_TR_TYPE => hrdata <= tr_type_reg;

                  when REG_TR_LVL0 => hrdata <= tr_lvl0_reg;

                  when REG_TR_LVL1 => hrdata <= tr_lvl1_reg;

                  when REG_TR_STAT => hrdata <= tr_stat_reg;

                  when REG_IRQ_ENA => hrdata <= irq_ena_reg;

                  when others => hrdata <= (others => '0');

                end case;

              end if;
            end if;
          end if;
        elsif hready = '1' then
          ahb_active_q <= '0';
          hreadyout    <= '1';
          hresp        <= HRESP_OKAY;
        end if;
      end if;
    end if;

  end process p_ahb;

  -- Input synchroniser stages
  p_input_sync : process (hclk, hresetn)
  begin

    if hresetn = '0' then

      for n in 0 to INPUT_STAGES - 1 loop

        input_regs(n) <= (others => '0');

      end loop;

      in_reg <= (others => '0');
    elsif rising_edge(hclk) then

      for n in 0 to INPUT_STAGES - 1 loop

        if n = 0 then
          input_regs(n) <= gpio_i;
        else
          input_regs(n) <= input_regs(n - 1);
        end if;

      end loop;

      in_reg <= input_regs(INPUT_STAGES - 1);
    end if;

  end process p_input_sync;

  -- Push-pull / open-drain outputs
  p_gpio_out : process (hclk, hresetn)
  begin

    if hresetn = '0' then
      gpio_o  <= (others => '0');
      gpio_oe <= (others => '0');
    elsif rising_edge(hclk) then

      for n in 0 to HDATA_SIZE - 1 loop

        if mode_reg(n) = '1' then
          gpio_o(n)  <= '0';
          gpio_oe(n) <= dir_reg(n) and not out_reg(n);
        else
          gpio_o(n)  <= out_reg(n);
          gpio_oe(n) <= dir_reg(n);
        end if;

      end loop;

    end if;

  end process p_gpio_out;

  -- Trigger edge detection
  p_edge_det : process (hclk, hresetn)
  begin

    if hresetn = '0' then
      tr_in_dly_reg       <= (others => '0');
      tr_rising_edge_reg  <= (others => '0');
      tr_falling_edge_reg <= (others => '0');
    elsif rising_edge(hclk) then
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg and not tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg and not in_reg;
    end if;

  end process p_edge_det;

  -- Select edge or level events according to the trigger configuration.
  p_tr_status : process (tr_type_reg, tr_lvl0_reg, tr_lvl1_reg, in_reg, tr_falling_edge_reg, tr_rising_edge_reg)
  begin

    for n in 0 to HDATA_SIZE - 1 loop

      if tr_type_reg(n) = '1' then
        tr_status(n) <= (tr_lvl0_reg(n) and tr_falling_edge_reg(n)) or (tr_lvl1_reg(n) and tr_rising_edge_reg(n));
      else
        tr_status(n) <= (tr_lvl0_reg(n) and not in_reg(n)) or (tr_lvl1_reg(n) and in_reg(n));
      end if;

    end loop;

  end process p_tr_status;

  -- Interrupt output
  p_irq : process (hclk, hresetn)
  begin

    if hresetn = '0' then
      irq_o <= '0';
    elsif rising_edge(hclk) then
      irq_o <= or_reduce_slv(irq_ena_reg and tr_stat_reg);
    end if;

  end process p_irq;

end architecture rtl;
