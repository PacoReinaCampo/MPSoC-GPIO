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

entity peripheral_gpio_ahb4 is
  generic (
    HADDR_SIZE : integer := 32;
    HDATA_SIZE : integer := 32
  );
  port (
    -- AHB-Lite Slave Interface
    HRESETn   : in  std_logic;
    HCLK      : in  std_logic;
    HSEL      : in  std_logic;
    HADDR     : in  std_logic_vector(HADDR_SIZE-1 downto 0);
    HWDATA    : in  std_logic_vector(HDATA_SIZE-1 downto 0);
    HRDATA    : out std_logic_vector(HDATA_SIZE-1 downto 0);
    HWRITE    : in  std_logic;
    HSIZE     : in  std_logic_vector(2 downto 0);
    HBURST    : in  std_logic_vector(2 downto 0);
    HPROT     : in  std_logic_vector(3 downto 0);
    HTRANS    : in  std_logic_vector(1 downto 0);
    HMASTLOCK : in  std_logic;
    HREADYOUT : out std_logic;
    HREADY    : in  std_logic;
    HRESP     : out std_logic;

    -- Interrupt
    irq_o     : out std_logic;

    -- External GPIO Interface
    gpio_i    : in  std_logic_vector(HDATA_SIZE-1 downto 0);
    gpio_o    : out std_logic_vector(HDATA_SIZE-1 downto 0);
    gpio_oe   : out std_logic_vector(HDATA_SIZE-1 downto 0)
  );
end peripheral_gpio_ahb4;

architecture rtl of peripheral_gpio_ahb4 is
  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  constant REG_MODE      : unsigned(3 downto 0) := "0000"; -- 0x00
  constant REG_DIRECTION : unsigned(3 downto 0) := "0001"; -- 0x04
  constant REG_OUTPUT    : unsigned(3 downto 0) := "0010"; -- 0x08
  constant REG_INPUT     : unsigned(3 downto 0) := "0011"; -- 0x0C
  constant REG_TR_TYPE   : unsigned(3 downto 0) := "0100"; -- 0x10
  constant REG_TR_LVL0   : unsigned(3 downto 0) := "0101"; -- 0x14
  constant REG_TR_LVL1   : unsigned(3 downto 0) := "0110"; -- 0x18
  constant REG_TR_STAT   : unsigned(3 downto 0) := "0111"; -- 0x1C
  constant REG_IRQ_ENA   : unsigned(3 downto 0) := "1000"; -- 0x20

  constant INPUT_STAGES : integer := 2;
  constant STRB_SIZE    : integer := HDATA_SIZE / 8;

  type input_stage_t is array (0 to INPUT_STAGES-1) of std_logic_vector(HDATA_SIZE-1 downto 0);

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------

  signal ahb_active_q : std_logic;
  signal ahb_write_q  : std_logic;
  signal ahb_addr_q   : std_logic_vector(HADDR_SIZE-1 downto 0);
  signal ahb_size_q   : std_logic_vector(2 downto 0);
  signal ahb_err_q    : std_logic;

  signal mode_reg            : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal dir_reg             : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal out_reg             : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal in_reg              : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal tr_type_reg         : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal tr_lvl0_reg         : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal tr_lvl1_reg         : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal tr_stat_reg         : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal irq_ena_reg         : std_logic_vector(HDATA_SIZE-1 downto 0);

  signal tr_in_dly_reg       : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal tr_rising_edge_reg  : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal tr_falling_edge_reg : std_logic_vector(HDATA_SIZE-1 downto 0);
  signal tr_status           : std_logic_vector(HDATA_SIZE-1 downto 0);

  signal input_regs          : input_stage_t;

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  function calc_be (
    size_i : std_logic_vector(2 downto 0);
    addr_i : std_logic_vector(HADDR_SIZE-1 downto 0)
  ) return std_logic_vector is
    variable base_be : unsigned(STRB_SIZE-1 downto 0);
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

  function apply_be (
    orig_val : std_logic_vector(HDATA_SIZE-1 downto 0);
    new_val  : std_logic_vector(HDATA_SIZE-1 downto 0);
    be_i     : std_logic_vector(STRB_SIZE-1 downto 0)
  ) return std_logic_vector is
    variable res : std_logic_vector(HDATA_SIZE-1 downto 0);
  begin
    res := orig_val;
    for idx in 0 to STRB_SIZE-1 loop
      if be_i(idx) = '1' then
        res(idx*8+7 downto idx*8) := new_val(idx*8+7 downto idx*8);
      end if;
    end loop;
    return res;
  end function apply_be;

  function apply_w1c (
    orig_val : std_logic_vector(HDATA_SIZE-1 downto 0);
    new_val  : std_logic_vector(HDATA_SIZE-1 downto 0);
    be_i     : std_logic_vector(STRB_SIZE-1 downto 0)
  ) return std_logic_vector is
    variable res : std_logic_vector(HDATA_SIZE-1 downto 0);
  begin
    res := orig_val;
    for idx in 0 to STRB_SIZE-1 loop
      if be_i(idx) = '1' then
        res(idx*8+7 downto idx*8) := orig_val(idx*8+7 downto idx*8) and not new_val(idx*8+7 downto idx*8);
      end if;
    end loop;
    return res;
  end function apply_w1c;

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

  -- AHB4-Lite Slave FSM & Register File
  ahb_proc : process (HCLK, HRESETn)
    variable addr_req_v   : boolean;
    variable addr_oob_v   : boolean;
    variable reg_idx_in_v : unsigned(3 downto 0);
    variable reg_idx_q_v  : unsigned(3 downto 0);
    variable be_v         : std_logic_vector(STRB_SIZE-1 downto 0);
    constant ZERO_HI      : std_logic_vector(HADDR_SIZE-1 downto 6) := (others => '0');
  begin
    if HRESETn = '0' then
      ahb_active_q <= '0';
      ahb_write_q  <= '0';
      ahb_addr_q   <= (others => '0');
      ahb_size_q   <= HSIZE_WORD;
      ahb_err_q    <= '0';
      HREADYOUT    <= '1';
      HRESP        <= HRESP_OKAY;
      HRDATA       <= (others => '0');

      mode_reg     <= (others => '0');
      dir_reg      <= (others => '0');
      out_reg      <= (others => '0');
      tr_type_reg  <= (others => '0');
      tr_lvl0_reg  <= (others => '0');
      tr_lvl1_reg  <= (others => '0');
      tr_stat_reg  <= (others => '0');
      irq_ena_reg  <= (others => '0');
    elsif rising_edge(HCLK) then
      tr_stat_reg <= tr_stat_reg or tr_status;

      addr_req_v   := (HSEL = '1' and HREADY = '1' and (HTRANS = HTRANS_NONSEQ or HTRANS = HTRANS_SEQ));
      reg_idx_in_v := unsigned(HADDR(5 downto 2));
      reg_idx_q_v  := unsigned(ahb_addr_q(5 downto 2));
      addr_oob_v   := (HADDR(HADDR_SIZE-1 downto 6) /= ZERO_HI) or (reg_idx_in_v > REG_IRQ_ENA);
      be_v         := calc_be(ahb_size_q, ahb_addr_q);

      if ahb_err_q = '1' then
        ahb_err_q    <= '0';
        HREADYOUT    <= '1';
        HRESP        <= HRESP_ERROR;
        ahb_active_q <= '0';
      else
        -- Complete previous data phase if it was a valid write
        if ahb_active_q = '1' and ahb_write_q = '1' and HREADY = '1' then
          case reg_idx_q_v is
            when REG_MODE      => mode_reg    <= apply_be(mode_reg, HWDATA, be_v);
            when REG_DIRECTION => dir_reg     <= apply_be(dir_reg, HWDATA, be_v);
            when REG_OUTPUT |
                 REG_INPUT     => out_reg     <= apply_be(out_reg, HWDATA, be_v);
            when REG_TR_TYPE   => tr_type_reg <= apply_be(tr_type_reg, HWDATA, be_v);
            when REG_TR_LVL0   => tr_lvl0_reg <= apply_be(tr_lvl0_reg, HWDATA, be_v);
            when REG_TR_LVL1   => tr_lvl1_reg <= apply_be(tr_lvl1_reg, HWDATA, be_v);
            when REG_TR_STAT   => tr_stat_reg <= apply_w1c(tr_stat_reg, HWDATA, be_v) or tr_status;
            when REG_IRQ_ENA   => irq_ena_reg <= apply_be(irq_ena_reg, HWDATA, be_v);
            when others        => null;
          end case;
        end if;

        -- Capture next address phase
        if addr_req_v then
          if addr_oob_v then
            ahb_err_q    <= '1';
            HREADYOUT    <= '0';
            HRESP        <= HRESP_ERROR;
            ahb_active_q <= '0';
            HRDATA       <= (others => '0');
          else
            HREADYOUT    <= '1';
            HRESP        <= HRESP_OKAY;
            ahb_active_q <= '1';
            ahb_write_q  <= HWRITE;
            ahb_addr_q   <= HADDR;
            ahb_size_q   <= HSIZE;

            if HWRITE = '0' then
              if ahb_active_q = '1' and ahb_write_q = '1' and HREADY = '1' and
                 reg_idx_q_v = reg_idx_in_v and reg_idx_in_v /= REG_INPUT then
                case reg_idx_in_v is
                  when REG_MODE      => HRDATA <= apply_be(mode_reg, HWDATA, be_v);
                  when REG_DIRECTION => HRDATA <= apply_be(dir_reg, HWDATA, be_v);
                  when REG_OUTPUT    => HRDATA <= apply_be(out_reg, HWDATA, be_v);
                  when REG_TR_TYPE   => HRDATA <= apply_be(tr_type_reg, HWDATA, be_v);
                  when REG_TR_LVL0   => HRDATA <= apply_be(tr_lvl0_reg, HWDATA, be_v);
                  when REG_TR_LVL1   => HRDATA <= apply_be(tr_lvl1_reg, HWDATA, be_v);
                  when REG_TR_STAT   => HRDATA <= apply_w1c(tr_stat_reg, HWDATA, be_v) or tr_status;
                  when REG_IRQ_ENA   => HRDATA <= apply_be(irq_ena_reg, HWDATA, be_v);
                  when others        => HRDATA <= (others => '0');
                end case;
              else
                case reg_idx_in_v is
                  when REG_MODE      => HRDATA <= mode_reg;
                  when REG_DIRECTION => HRDATA <= dir_reg;
                  when REG_OUTPUT    => HRDATA <= out_reg;
                  when REG_INPUT     => HRDATA <= in_reg;
                  when REG_TR_TYPE   => HRDATA <= tr_type_reg;
                  when REG_TR_LVL0   => HRDATA <= tr_lvl0_reg;
                  when REG_TR_LVL1   => HRDATA <= tr_lvl1_reg;
                  when REG_TR_STAT   => HRDATA <= tr_stat_reg;
                  when REG_IRQ_ENA   => HRDATA <= irq_ena_reg;
                  when others        => HRDATA <= (others => '0');
                end case;
              end if;
            end if;
          end if;
        elsif HREADY = '1' then
          ahb_active_q <= '0';
          HREADYOUT    <= '1';
          HRESP        <= HRESP_OKAY;
        end if;
      end if;
    end if;
  end process ahb_proc;

  -- Input synchroniser stages
  input_sync_proc : process (HCLK, HRESETn)
  begin
    if HRESETn = '0' then
      for n in 0 to INPUT_STAGES-1 loop
        input_regs(n) <= (others => '0');
      end loop;
      in_reg <= (others => '0');
    elsif rising_edge(HCLK) then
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

  -- Push-pull / open-drain outputs
  gpio_out_proc : process (HCLK, HRESETn)
  begin
    if HRESETn = '0' then
      gpio_o  <= (others => '0');
      gpio_oe <= (others => '0');
    elsif rising_edge(HCLK) then
      for n in 0 to HDATA_SIZE-1 loop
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

  -- Trigger edge detection
  edge_det_proc : process (HCLK, HRESETn)
  begin
    if HRESETn = '0' then
      tr_in_dly_reg       <= (others => '0');
      tr_rising_edge_reg  <= (others => '0');
      tr_falling_edge_reg <= (others => '0');
    elsif rising_edge(HCLK) then
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg and not tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg and not in_reg;
    end if;
  end process edge_det_proc;

  tr_status_proc : process (tr_type_reg, tr_lvl0_reg, tr_lvl1_reg, in_reg, tr_falling_edge_reg, tr_rising_edge_reg)
  begin
    for n in 0 to HDATA_SIZE-1 loop
      if tr_type_reg(n) = '1' then
        tr_status(n) <= (tr_lvl0_reg(n) and tr_falling_edge_reg(n)) or (tr_lvl1_reg(n) and tr_rising_edge_reg(n));
      else
        tr_status(n) <= (tr_lvl0_reg(n) and not in_reg(n)) or (tr_lvl1_reg(n) and in_reg(n));
      end if;
    end loop;
  end process tr_status_proc;

  -- Interrupt output
  irq_proc : process (HCLK, HRESETn)
  begin
    if HRESETn = '0' then
      irq_o <= '0';
    elsif rising_edge(HCLK) then
      irq_o <= or_reduce_slv(irq_ena_reg and tr_stat_reg);
    end if;
  end process irq_proc;

end rtl;
