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
--              AMBA4 APB-Lite Bus Interface                                  --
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

-- Memory-mapped GPIO controller with an APB4 interface.

entity peripheral_gpio_apb4 is
  generic (
    PDATA_SIZE : integer := 8;  -- must be a multiple of 8
    PADDR_SIZE : integer := 4
  );
  port (
    -- APB4 clock, active-low reset and bus signals.
    presetn : in    std_logic;
    pclk    : in    std_logic;
    psel    : in    std_logic;
    penable : in    std_logic;
    paddr   : in    std_logic_vector(PADDR_SIZE - 1 downto 0);
    pwrite  : in    std_logic;
    pstrb   : in    std_logic_vector(PDATA_SIZE / 8 - 1 downto 0);
    pwdata  : in    std_logic_vector(PDATA_SIZE - 1 downto 0);
    prdata  : out   std_logic_vector(PDATA_SIZE - 1 downto 0);
    pready  : out   std_logic;
    pslverr : out   std_logic;

    -- Interrupt output for enabled GPIO events.
    irq_o : out   std_logic;

    -- Pin samples, drive values and output enables.
    gpio_i  : in    std_logic_vector(PDATA_SIZE - 1 downto 0);
    gpio_o  : out   std_logic_vector(PDATA_SIZE - 1 downto 0);
    gpio_oe : out   std_logic_vector(PDATA_SIZE - 1 downto 0)
  );
end entity peripheral_gpio_apb4;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_gpio_apb4 is

  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  -- GPIO register addresses used by the decoder.
  constant MODE      : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(0, PADDR_SIZE));
  constant DIRECTION : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(1, PADDR_SIZE));
  constant OUTPUT    : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(2, PADDR_SIZE));
  constant INPUT     : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(3, PADDR_SIZE));
  constant TR_TYPE   : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(4, PADDR_SIZE));
  constant TR_LVL0   : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(5, PADDR_SIZE));
  constant TR_LVL1   : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(6, PADDR_SIZE));
  constant TR_STAT   : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(7, PADDR_SIZE));
  constant IRQ_ENA   : std_logic_vector(PADDR_SIZE - 1 downto 0) := std_logic_vector(to_unsigned(8, PADDR_SIZE));

  -- Number of input sampling stages.
  constant INPUT_STAGES : integer := 2;
  constant STRB_SIZE    : integer := PDATA_SIZE / 8;

  -- Pipeline of input samples from the GPIO pins.

  type input_stage_t is array (0 to INPUT_STAGES - 1) of std_logic_vector(PDATA_SIZE - 1 downto 0);

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------

  -- GPIO configuration, sampled inputs and interrupt registers.
  signal mode_reg    : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal dir_reg     : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal out_reg     : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal in_reg      : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal tr_type_reg : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal tr_lvl0_reg : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal tr_lvl1_reg : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal tr_stat_reg : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal irq_ena_reg : std_logic_vector(PDATA_SIZE - 1 downto 0);

  -- Input history and trigger detection signals.
  signal tr_in_dly_reg       : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal tr_rising_edge_reg  : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal tr_falling_edge_reg : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal tr_status           : std_logic_vector(PDATA_SIZE - 1 downto 0);

  -- Pipeline of sampled GPIO inputs.
  signal input_regs : input_stage_t;

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  -- Match a write transfer to the selected register.

  function is_write_to_adr (
    -- Bus selection, transfer control and target address.
    sel_i       : std_logic;
    ena_i       : std_logic;
    wr_i        : std_logic;
    cur_addr    : std_logic_vector(PADDR_SIZE - 1 downto 0);
    target_addr : std_logic_vector(PADDR_SIZE - 1 downto 0)
  ) return boolean is
  begin

    return (sel_i = '1' and ena_i = '1' and wr_i = '1' and cur_addr = target_addr);

  end function is_write_to_adr;

  -- Merge write data into the selected register bytes.

  function get_write_value (
    -- Previous value, write payload and byte selection.
    orig_val : std_logic_vector(PDATA_SIZE - 1 downto 0);
    wdata_i  : std_logic_vector(PDATA_SIZE - 1 downto 0);
    strb_i   : std_logic_vector(STRB_SIZE - 1 downto 0)
  ) return std_logic_vector is

    -- Working result for the selected operation.
    variable res : std_logic_vector(PDATA_SIZE - 1 downto 0);

  begin

    res := orig_val;

    for idx in 0 to STRB_SIZE - 1 loop

      if strb_i(idx) = '1' then
        res(idx * 8 + 7 downto idx * 8) := wdata_i(idx * 8 + 7 downto idx * 8);
      end if;

    end loop;

    return res;

  end function get_write_value;

  -- Apply write-one-to-clear semantics to the selected bytes.

  function get_clearonwrite_value (
    -- Previous value, write payload and byte selection.
    orig_val : std_logic_vector(PDATA_SIZE - 1 downto 0);
    wdata_i  : std_logic_vector(PDATA_SIZE - 1 downto 0);
    strb_i   : std_logic_vector(STRB_SIZE - 1 downto 0)
  ) return std_logic_vector is

    -- Working result for the selected operation.
    variable res : std_logic_vector(PDATA_SIZE - 1 downto 0);

  begin

    res := orig_val;

    for idx in 0 to STRB_SIZE - 1 loop

      if strb_i(idx) = '1' then
        res(idx * 8 + 7 downto idx * 8) := orig_val(idx * 8 + 7 downto idx * 8) and not wdata_i(idx * 8 + 7 downto idx * 8);
      end if;

    end loop;

    return res;

  end function get_clearonwrite_value;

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

  pready  <= '1';
  pslverr <= '0';

  -- APB Writes
  p_apb_writes : process (pclk, presetn)
  begin

    if presetn = '0' then
      mode_reg    <= (others => '0');
      dir_reg     <= (others => '0');
      out_reg     <= (others => '0');
      tr_type_reg <= (others => '0');
      tr_lvl0_reg <= (others => '0');
      tr_lvl1_reg <= (others => '0');
      tr_stat_reg <= (others => '0');
      irq_ena_reg <= (others => '0');
    elsif rising_edge(pclk) then
      if is_write_to_adr(psel, penable, pwrite, paddr, MODE) then
        mode_reg <= get_write_value(mode_reg, pwdata, pstrb);
      end if;
      if is_write_to_adr(psel, penable, pwrite, paddr, DIRECTION) then
        dir_reg <= get_write_value(dir_reg, pwdata, pstrb);
      end if;
      if is_write_to_adr(psel, penable, pwrite, paddr, OUTPUT) or
         is_write_to_adr(psel, penable, pwrite, paddr, INPUT) then
        out_reg <= get_write_value(out_reg, pwdata, pstrb);
      end if;
      if is_write_to_adr(psel, penable, pwrite, paddr, TR_TYPE) then
        tr_type_reg <= get_write_value(tr_type_reg, pwdata, pstrb);
      end if;
      if is_write_to_adr(psel, penable, pwrite, paddr, TR_LVL0) then
        tr_lvl0_reg <= get_write_value(tr_lvl0_reg, pwdata, pstrb);
      end if;
      if is_write_to_adr(psel, penable, pwrite, paddr, TR_LVL1) then
        tr_lvl1_reg <= get_write_value(tr_lvl1_reg, pwdata, pstrb);
      end if;
      if is_write_to_adr(psel, penable, pwrite, paddr, TR_STAT) then
        tr_stat_reg <= get_clearonwrite_value(tr_stat_reg, pwdata, pstrb) or tr_status;
      else
        tr_stat_reg <= tr_stat_reg or tr_status;
      end if;
      if is_write_to_adr(psel, penable, pwrite, paddr, IRQ_ENA) then
        irq_ena_reg <= get_write_value(irq_ena_reg, pwdata, pstrb);
      end if;
    end if;

  end process p_apb_writes;

  -- APB Reads
  p_apb_reads : process (pclk, presetn)
  begin

    if presetn = '0' then
      prdata <= (others => '0');
    elsif rising_edge(pclk) then
      if psel = '1' and pwrite = '0' then
        if paddr = MODE then
          prdata <= mode_reg;
        elsif paddr = DIRECTION then
          prdata <= dir_reg;
        elsif paddr = OUTPUT then
          prdata <= out_reg;
        elsif paddr = INPUT then
          prdata <= in_reg;
        elsif paddr = TR_TYPE then
          prdata <= tr_type_reg;
        elsif paddr = TR_LVL0 then
          prdata <= tr_lvl0_reg;
        elsif paddr = TR_LVL1 then
          prdata <= tr_lvl1_reg;
        elsif paddr = TR_STAT then
          prdata <= tr_stat_reg;
        elsif paddr = IRQ_ENA then
          prdata <= irq_ena_reg;
        else
          prdata <= (others => '0');
        end if;
      end if;
    end if;

  end process p_apb_reads;

  -- Input synchroniser stages
  p_input_sync : process (pclk, presetn)
  begin

    if presetn = '0' then

      for n in 0 to INPUT_STAGES - 1 loop

        input_regs(n) <= (others => '0');

      end loop;

      in_reg <= (others => '0');
    elsif rising_edge(pclk) then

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

  -- Push-pull (mode=0) / Open-drain (mode=1) outputs and output enables
  p_gpio_out : process (pclk, presetn)
  begin

    if presetn = '0' then
      gpio_o  <= (others => '0');
      gpio_oe <= (others => '0');
    elsif rising_edge(pclk) then

      for n in 0 to PDATA_SIZE - 1 loop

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

  -- Edge / Level trigger detection
  p_edge_det : process (pclk, presetn)
  begin

    if presetn = '0' then
      tr_in_dly_reg       <= (others => '0');
      tr_rising_edge_reg  <= (others => '0');
      tr_falling_edge_reg <= (others => '0');
    elsif rising_edge(pclk) then
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg and not tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg and not in_reg;
    end if;

  end process p_edge_det;

  -- Select edge or level events according to the trigger configuration.
  p_tr_status : process (tr_type_reg, tr_lvl0_reg, tr_lvl1_reg, in_reg, tr_falling_edge_reg, tr_rising_edge_reg)
  begin

    for n in 0 to PDATA_SIZE - 1 loop

      if tr_type_reg(n) = '1' then
        tr_status(n) <= (tr_lvl0_reg(n) and tr_falling_edge_reg(n)) or (tr_lvl1_reg(n) and tr_rising_edge_reg(n));
      else
        tr_status(n) <= (tr_lvl0_reg(n) and not in_reg(n)) or (tr_lvl1_reg(n) and in_reg(n));
      end if;

    end loop;

  end process p_tr_status;

  -- Interrupt output
  p_irq : process (pclk, presetn)
  begin

    if presetn = '0' then
      irq_o <= '0';
    elsif rising_edge(pclk) then
      irq_o <= or_reduce_slv(irq_ena_reg and tr_stat_reg);
    end if;

  end process p_irq;

end architecture rtl;
