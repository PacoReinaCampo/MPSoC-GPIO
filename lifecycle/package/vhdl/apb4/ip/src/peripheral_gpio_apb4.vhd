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

entity peripheral_gpio_apb4 is
  generic (
    PDATA_SIZE : integer := 8;  -- must be a multiple of 8
    PADDR_SIZE : integer := 4
  );
  port (
    PRESETn : in  std_logic;
    PCLK    : in  std_logic;
    PSEL    : in  std_logic;
    PENABLE : in  std_logic;
    PADDR   : in  std_logic_vector(PADDR_SIZE-1 downto 0);
    PWRITE  : in  std_logic;
    PSTRB   : in  std_logic_vector(PDATA_SIZE/8-1 downto 0);
    PWDATA  : in  std_logic_vector(PDATA_SIZE-1 downto 0);
    PRDATA  : out std_logic_vector(PDATA_SIZE-1 downto 0);
    PREADY  : out std_logic;
    PSLVERR : out std_logic;

    irq_o   : out std_logic;

    gpio_i  : in  std_logic_vector(PDATA_SIZE-1 downto 0);
    gpio_o  : out std_logic_vector(PDATA_SIZE-1 downto 0);
    gpio_oe : out std_logic_vector(PDATA_SIZE-1 downto 0)
  );
end peripheral_gpio_apb4;

architecture rtl of peripheral_gpio_apb4 is
  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  constant MODE      : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(0, PADDR_SIZE));
  constant DIRECTION : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(1, PADDR_SIZE));
  constant OUTPUT    : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(2, PADDR_SIZE));
  constant INPUT     : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(3, PADDR_SIZE));
  constant TR_TYPE   : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(4, PADDR_SIZE));
  constant TR_LVL0   : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(5, PADDR_SIZE));
  constant TR_LVL1   : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(6, PADDR_SIZE));
  constant TR_STAT   : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(7, PADDR_SIZE));
  constant IRQ_ENA   : std_logic_vector(PADDR_SIZE-1 downto 0) := std_logic_vector(to_unsigned(8, PADDR_SIZE));

  constant INPUT_STAGES : integer := 2;
  constant STRB_SIZE    : integer := PDATA_SIZE / 8;

  type input_stage_t is array (0 to INPUT_STAGES-1) of std_logic_vector(PDATA_SIZE-1 downto 0);

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------

  signal mode_reg            : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal dir_reg             : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal out_reg             : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal in_reg              : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal tr_type_reg         : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal tr_lvl0_reg         : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal tr_lvl1_reg         : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal tr_stat_reg         : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal irq_ena_reg         : std_logic_vector(PDATA_SIZE-1 downto 0);

  signal tr_in_dly_reg       : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal tr_rising_edge_reg  : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal tr_falling_edge_reg : std_logic_vector(PDATA_SIZE-1 downto 0);
  signal tr_status           : std_logic_vector(PDATA_SIZE-1 downto 0);

  signal input_regs          : input_stage_t;

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  function is_write_to_adr (
    sel_i       : std_logic;
    ena_i       : std_logic;
    wr_i        : std_logic;
    cur_addr    : std_logic_vector(PADDR_SIZE-1 downto 0);
    target_addr : std_logic_vector(PADDR_SIZE-1 downto 0)
  ) return boolean is
  begin
    return (sel_i = '1' and ena_i = '1' and wr_i = '1' and cur_addr = target_addr);
  end function is_write_to_adr;

  function get_write_value (
    orig_val : std_logic_vector(PDATA_SIZE-1 downto 0);
    wdata_i  : std_logic_vector(PDATA_SIZE-1 downto 0);
    strb_i   : std_logic_vector(STRB_SIZE-1 downto 0)
  ) return std_logic_vector is
    variable res : std_logic_vector(PDATA_SIZE-1 downto 0);
  begin
    res := orig_val;
    for idx in 0 to STRB_SIZE-1 loop
      if strb_i(idx) = '1' then
        res(idx*8+7 downto idx*8) := wdata_i(idx*8+7 downto idx*8);
      end if;
    end loop;
    return res;
  end function get_write_value;

  function get_clearonwrite_value (
    orig_val : std_logic_vector(PDATA_SIZE-1 downto 0);
    wdata_i  : std_logic_vector(PDATA_SIZE-1 downto 0);
    strb_i   : std_logic_vector(STRB_SIZE-1 downto 0)
  ) return std_logic_vector is
    variable res : std_logic_vector(PDATA_SIZE-1 downto 0);
  begin
    res := orig_val;
    for idx in 0 to STRB_SIZE-1 loop
      if strb_i(idx) = '1' then
        res(idx*8+7 downto idx*8) := orig_val(idx*8+7 downto idx*8) and not wdata_i(idx*8+7 downto idx*8);
      end if;
    end loop;
    return res;
  end function get_clearonwrite_value;

  function or_reduce_slv (v : std_logic_vector) return std_logic is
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

  PREADY  <= '1';
  PSLVERR <= '0';

  -- APB Writes
  apb_writes_proc : process (PCLK, PRESETn)
  begin
    if PRESETn = '0' then
      mode_reg    <= (others => '0');
      dir_reg     <= (others => '0');
      out_reg     <= (others => '0');
      tr_type_reg <= (others => '0');
      tr_lvl0_reg <= (others => '0');
      tr_lvl1_reg <= (others => '0');
      tr_stat_reg <= (others => '0');
      irq_ena_reg <= (others => '0');
    elsif rising_edge(PCLK) then
      if is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, MODE) then
        mode_reg <= get_write_value(mode_reg, PWDATA, PSTRB);
      end if;
      if is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, DIRECTION) then
        dir_reg <= get_write_value(dir_reg, PWDATA, PSTRB);
      end if;
      if is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, OUTPUT) or
         is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, INPUT) then
        out_reg <= get_write_value(out_reg, PWDATA, PSTRB);
      end if;
      if is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, TR_TYPE) then
        tr_type_reg <= get_write_value(tr_type_reg, PWDATA, PSTRB);
      end if;
      if is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, TR_LVL0) then
        tr_lvl0_reg <= get_write_value(tr_lvl0_reg, PWDATA, PSTRB);
      end if;
      if is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, TR_LVL1) then
        tr_lvl1_reg <= get_write_value(tr_lvl1_reg, PWDATA, PSTRB);
      end if;
      if is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, TR_STAT) then
        tr_stat_reg <= get_clearonwrite_value(tr_stat_reg, PWDATA, PSTRB) or tr_status;
      else
        tr_stat_reg <= tr_stat_reg or tr_status;
      end if;
      if is_write_to_adr(PSEL, PENABLE, PWRITE, PADDR, IRQ_ENA) then
        irq_ena_reg <= get_write_value(irq_ena_reg, PWDATA, PSTRB);
      end if;
    end if;
  end process apb_writes_proc;

  -- APB Reads
  apb_reads_proc : process (PCLK, PRESETn)
  begin
    if PRESETn = '0' then
      PRDATA <= (others => '0');
    elsif rising_edge(PCLK) then
      if PSEL = '1' and PWRITE = '0' then
        if PADDR = MODE then
          PRDATA <= mode_reg;
        elsif PADDR = DIRECTION then
          PRDATA <= dir_reg;
        elsif PADDR = OUTPUT then
          PRDATA <= out_reg;
        elsif PADDR = INPUT then
          PRDATA <= in_reg;
        elsif PADDR = TR_TYPE then
          PRDATA <= tr_type_reg;
        elsif PADDR = TR_LVL0 then
          PRDATA <= tr_lvl0_reg;
        elsif PADDR = TR_LVL1 then
          PRDATA <= tr_lvl1_reg;
        elsif PADDR = TR_STAT then
          PRDATA <= tr_stat_reg;
        elsif PADDR = IRQ_ENA then
          PRDATA <= irq_ena_reg;
        else
          PRDATA <= (others => '0');
        end if;
      end if;
    end if;
  end process apb_reads_proc;

  -- Input synchroniser stages
  input_sync_proc : process (PCLK, PRESETn)
  begin
    if PRESETn = '0' then
      for n in 0 to INPUT_STAGES-1 loop
        input_regs(n) <= (others => '0');
      end loop;
      in_reg <= (others => '0');
    elsif rising_edge(PCLK) then
      for n in 0 to INPUT_STAGES-1 loop
        if n = 0 then
          input_regs(n) <= gpio_i;
        else
          input_regs(n) <= input_regs(n-1);
        end if;
      end loop;
      in_reg <= input_regs(INPUT_STAGES-1);
    end if;
  end process input_sync_proc;

  -- Push-pull (mode=0) / Open-drain (mode=1) outputs and output enables
  gpio_out_proc : process (PCLK, PRESETn)
  begin
    if PRESETn = '0' then
      gpio_o  <= (others => '0');
      gpio_oe <= (others => '0');
    elsif rising_edge(PCLK) then
      for n in 0 to PDATA_SIZE-1 loop
        if mode_reg(n) = '1' then
          gpio_o(n)  <= '0';
          gpio_oe(n) <= dir_reg(n) and not out_reg(n);
        else
          gpio_o(n)  <= out_reg(n);
          gpio_oe(n) <= dir_reg(n);
        end if;
      end loop;
    end if;
  end process gpio_out_proc;

  -- Edge / Level trigger detection
  edge_det_proc : process (PCLK, PRESETn)
  begin
    if PRESETn = '0' then
      tr_in_dly_reg       <= (others => '0');
      tr_rising_edge_reg  <= (others => '0');
      tr_falling_edge_reg <= (others => '0');
    elsif rising_edge(PCLK) then
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg and not tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg and not in_reg;
    end if;
  end process edge_det_proc;

  tr_status_proc : process (tr_type_reg, tr_lvl0_reg, tr_lvl1_reg, in_reg, tr_falling_edge_reg, tr_rising_edge_reg)
  begin
    for n in 0 to PDATA_SIZE-1 loop
      if tr_type_reg(n) = '1' then
        tr_status(n) <= (tr_lvl0_reg(n) and tr_falling_edge_reg(n)) or (tr_lvl1_reg(n) and tr_rising_edge_reg(n));
      else
        tr_status(n) <= (tr_lvl0_reg(n) and not in_reg(n)) or (tr_lvl1_reg(n) and in_reg(n));
      end if;
    end loop;
  end process tr_status_proc;

  -- Interrupt output
  irq_proc : process (PCLK, PRESETn)
  begin
    if PRESETn = '0' then
      irq_o <= '0';
    elsif rising_edge(PCLK) then
      irq_o <= or_reduce_slv(irq_ena_reg and tr_stat_reg);
    end if;
  end process irq_proc;

end rtl;
