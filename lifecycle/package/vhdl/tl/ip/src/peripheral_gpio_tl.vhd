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
--              TileLink TL-UL Bus Interface                                  --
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

use work.peripheral_tl_pkg.all;

entity peripheral_gpio_tl is
  generic (
    ADDR_WIDTH   : integer := TL_ADDR_WIDTH;
    DATA_WIDTH   : integer := TL_DATA_WIDTH;
    MASK_WIDTH   : integer := TL_MASK_WIDTH;
    SIZE_WIDTH   : integer := TL_SIZE_WIDTH;
    SOURCE_WIDTH : integer := TL_SOURCE_WIDTH
  );
  port (
    -- Global Signals
    clk       : in  std_logic;
    rst_n     : in  std_logic;

    -- Channel A (Master -> Slave)
    a_valid   : in  std_logic;
    a_ready   : out std_logic;
    a_opcode  : in  std_logic_vector(2 downto 0);
    a_param   : in  std_logic_vector(2 downto 0);
    a_size    : in  std_logic_vector(SIZE_WIDTH-1 downto 0);
    a_source  : in  std_logic_vector(SOURCE_WIDTH-1 downto 0);
    a_address : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
    a_mask    : in  std_logic_vector(MASK_WIDTH-1 downto 0);
    a_data    : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    a_corrupt : in  std_logic;

    -- Channel D (Slave -> Master)
    d_valid   : out std_logic;
    d_ready   : in  std_logic;
    d_opcode  : out std_logic_vector(2 downto 0);
    d_param   : out std_logic_vector(1 downto 0);
    d_size    : out std_logic_vector(SIZE_WIDTH-1 downto 0);
    d_source  : out std_logic_vector(SOURCE_WIDTH-1 downto 0);
    d_sink    : out std_logic;
    d_denied  : out std_logic;
    d_data    : out std_logic_vector(DATA_WIDTH-1 downto 0);
    d_corrupt : out std_logic;

    -- Interrupt
    irq_o     : out std_logic;

    -- External GPIO Interface
    gpio_i    : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    gpio_o    : out std_logic_vector(DATA_WIDTH-1 downto 0);
    gpio_oe   : out std_logic_vector(DATA_WIDTH-1 downto 0)
  );
end peripheral_gpio_tl;

architecture rtl of peripheral_gpio_tl is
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

  type input_stage_t is array (0 to INPUT_STAGES-1) of std_logic_vector(DATA_WIDTH-1 downto 0);

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------

  signal d_valid_q           : std_logic;
  signal a_ready_s           : std_logic;

  signal mode_reg            : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal dir_reg             : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal out_reg             : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal in_reg              : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_type_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_lvl0_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_lvl1_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_stat_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal irq_ena_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);

  signal tr_in_dly_reg       : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_rising_edge_reg  : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_falling_edge_reg : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_status           : std_logic_vector(DATA_WIDTH-1 downto 0);

  signal input_regs          : input_stage_t;

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  function apply_mask (
    orig_val : std_logic_vector(DATA_WIDTH-1 downto 0);
    new_val  : std_logic_vector(DATA_WIDTH-1 downto 0);
    mask_i   : std_logic_vector(MASK_WIDTH-1 downto 0)
  ) return std_logic_vector is
    variable res : std_logic_vector(DATA_WIDTH-1 downto 0);
  begin
    res := orig_val;
    for idx in 0 to MASK_WIDTH-1 loop
      if mask_i(idx) = '1' then
        res(idx*8+7 downto idx*8) := new_val(idx*8+7 downto idx*8);
      end if;
    end loop;
    return res;
  end function apply_mask;

  function apply_w1c (
    orig_val : std_logic_vector(DATA_WIDTH-1 downto 0);
    new_val  : std_logic_vector(DATA_WIDTH-1 downto 0);
    mask_i   : std_logic_vector(MASK_WIDTH-1 downto 0)
  ) return std_logic_vector is
    variable res : std_logic_vector(DATA_WIDTH-1 downto 0);
  begin
    res := orig_val;
    for idx in 0 to MASK_WIDTH-1 loop
      if mask_i(idx) = '1' then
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

  a_ready_s <= not d_valid_q;
  a_ready   <= a_ready_s;
  d_valid   <= d_valid_q;

  -- TileLink TL-UL Channel A/D Handler & Register File
  tl_proc : process (clk, rst_n)
    variable reg_idx_v : unsigned(3 downto 0);
    variable oob_v     : boolean;
    constant ZERO_HI   : std_logic_vector(ADDR_WIDTH-1 downto 6) := (others => '0');
  begin
    if rst_n = '0' then
      d_valid_q   <= '0';
      d_opcode    <= TL_D_ACCESS_ACK;
      d_param     <= "00";
      d_size      <= (others => '0');
      d_source    <= (others => '0');
      d_sink      <= '0';
      d_denied    <= '0';
      d_data      <= (others => '0');
      d_corrupt   <= '0';

      mode_reg    <= (others => '0');
      dir_reg     <= (others => '0');
      out_reg     <= (others => '0');
      tr_type_reg <= (others => '0');
      tr_lvl0_reg <= (others => '0');
      tr_lvl1_reg <= (others => '0');
      tr_stat_reg <= (others => '0');
      irq_ena_reg <= (others => '0');
    elsif rising_edge(clk) then
      tr_stat_reg <= tr_stat_reg or tr_status;

      if d_valid_q = '1' and d_ready = '1' then
        d_valid_q <= '0';
      end if;

      if a_valid = '1' and a_ready_s = '1' then
        reg_idx_v := unsigned(a_address(5 downto 2));
        oob_v     := (a_address(ADDR_WIDTH-1 downto 6) /= ZERO_HI) or (reg_idx_v > REG_IRQ_ENA);

        d_valid_q <= '1';
        d_param   <= "00";
        d_size    <= a_size;
        d_source  <= a_source;
        d_sink    <= '0';

        case a_opcode is
          when TL_A_PUT_FULL_DATA | TL_A_PUT_PARTIAL_DATA =>
            d_opcode  <= TL_D_ACCESS_ACK;
            d_data    <= (others => '0');
            d_corrupt <= '0';
            if oob_v or a_corrupt = '1' then
              d_denied <= '1';
            else
              d_denied <= '0';
              case reg_idx_v is
                when REG_MODE      => mode_reg    <= apply_mask(mode_reg, a_data, a_mask);
                when REG_DIRECTION => dir_reg     <= apply_mask(dir_reg, a_data, a_mask);
                when REG_OUTPUT |
                     REG_INPUT     => out_reg     <= apply_mask(out_reg, a_data, a_mask);
                when REG_TR_TYPE   => tr_type_reg <= apply_mask(tr_type_reg, a_data, a_mask);
                when REG_TR_LVL0   => tr_lvl0_reg <= apply_mask(tr_lvl0_reg, a_data, a_mask);
                when REG_TR_LVL1   => tr_lvl1_reg <= apply_mask(tr_lvl1_reg, a_data, a_mask);
                when REG_TR_STAT   => tr_stat_reg <= apply_w1c(tr_stat_reg, a_data, a_mask) or tr_status;
                when REG_IRQ_ENA   => irq_ena_reg <= apply_mask(irq_ena_reg, a_data, a_mask);
                when others        => null;
              end case;
            end if;

          when TL_A_GET =>
            d_opcode <= TL_D_ACCESS_ACK_DATA;
            if oob_v or a_corrupt = '1' then
              d_denied  <= '1';
              d_corrupt <= '1';
              d_data    <= (others => '0');
            else
              d_denied  <= '0';
              d_corrupt <= '0';
              case reg_idx_v is
                when REG_MODE      => d_data <= mode_reg;
                when REG_DIRECTION => d_data <= dir_reg;
                when REG_OUTPUT    => d_data <= out_reg;
                when REG_INPUT     => d_data <= in_reg;
                when REG_TR_TYPE   => d_data <= tr_type_reg;
                when REG_TR_LVL0   => d_data <= tr_lvl0_reg;
                when REG_TR_LVL1   => d_data <= tr_lvl1_reg;
                when REG_TR_STAT   => d_data <= tr_stat_reg;
                when REG_IRQ_ENA   => d_data <= irq_ena_reg;
                when others        => d_data <= (others => '0');
              end case;
            end if;

          when others =>
            d_opcode  <= TL_D_ACCESS_ACK;
            d_denied  <= '1';
            d_corrupt <= '0';
            d_data    <= (others => '0');
        end case;
      end if;
    end if;
  end process tl_proc;

  -- Input synchroniser stages
  input_sync_proc : process (clk, rst_n)
  begin
    if rst_n = '0' then
      for n in 0 to INPUT_STAGES-1 loop
        input_regs(n) <= (others => '0');
      end loop;
      in_reg <= (others => '0');
    elsif rising_edge(clk) then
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
  gpio_out_proc : process (clk, rst_n)
  begin
    if rst_n = '0' then
      gpio_o  <= (others => '0');
      gpio_oe <= (others => '0');
    elsif rising_edge(clk) then
      for n in 0 to DATA_WIDTH-1 loop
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
  edge_det_proc : process (clk, rst_n)
  begin
    if rst_n = '0' then
      tr_in_dly_reg       <= (others => '0');
      tr_rising_edge_reg  <= (others => '0');
      tr_falling_edge_reg <= (others => '0');
    elsif rising_edge(clk) then
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg and not tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg and not in_reg;
    end if;
  end process edge_det_proc;

  tr_status_proc : process (tr_type_reg, tr_lvl0_reg, tr_lvl1_reg, in_reg, tr_falling_edge_reg, tr_rising_edge_reg)
  begin
    for n in 0 to DATA_WIDTH-1 loop
      if tr_type_reg(n) = '1' then
        tr_status(n) <= (tr_lvl0_reg(n) and tr_falling_edge_reg(n)) or (tr_lvl1_reg(n) and tr_rising_edge_reg(n));
      else
        tr_status(n) <= (tr_lvl0_reg(n) and not in_reg(n)) or (tr_lvl1_reg(n) and in_reg(n));
      end if;
    end loop;
  end process tr_status_proc;

  -- Interrupt output
  irq_proc : process (clk, rst_n)
  begin
    if rst_n = '0' then
      irq_o <= '0';
    elsif rising_edge(clk) then
      irq_o <= or_reduce_slv(irq_ena_reg and tr_stat_reg);
    end if;
  end process irq_proc;

end rtl;
