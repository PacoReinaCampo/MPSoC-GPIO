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
--              MPSoC-GPIO Verification                                       --
--              Osvvm PERIPHERAL GPIO Testbench               --
--              TileLink TL-UL Bus Interface                  --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2022-2025 by the author(s)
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
  use std.env.all;

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_tl_pkg.all;
  use work.peripheral_osvvm_design_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Compare the TileLink GPIO controller with its reference on the same stimulus.

entity peripheral_osvvm_tb is
end entity peripheral_osvvm_tb;

-- Drive common inputs and check both sets of responses.

architecture test of peripheral_osvvm_tb is

  -- Common TileLink stimulus for both instances.
  signal clk       : std_logic                                      := '0';
  signal rst_n     : std_logic                                      := '0';
  signal a_valid   : std_logic                                      := '0';
  signal a_opcode  : std_logic_vector(2 downto 0)                   := OPCODE_TL_A_GET;
  signal a_param   : std_logic_vector(2 downto 0)                   := (others => '0');
  signal a_size    : std_logic_vector(TL_SIZE_WIDTH - 1 downto 0)   := "10";
  signal a_source  : std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0) := (others => '0');
  signal a_address : std_logic_vector(TL_ADDR_WIDTH - 1 downto 0)   := (others => '0');
  signal a_mask    : std_logic_vector(TL_MASK_WIDTH - 1 downto 0)   := (others => '1');
  signal a_data    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0)   := (others => '0');
  signal a_corrupt : std_logic                                      := '0';
  signal d_ready   : std_logic                                      := '1';
  signal gpio_i    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0)   := (others => '0');

  -- Paired design and reference outputs for comparison.
  signal a_ready_dut   : std_logic;
  signal a_ready_ref   : std_logic;
  signal d_valid_dut   : std_logic;
  signal d_valid_ref   : std_logic;
  signal d_opcode_dut  : std_logic_vector(2 downto 0);
  signal d_opcode_ref  : std_logic_vector(2 downto 0);
  signal d_param_dut   : std_logic_vector(1 downto 0);
  signal d_param_ref   : std_logic_vector(1 downto 0);
  signal d_size_dut    : std_logic_vector(TL_SIZE_WIDTH - 1 downto 0);
  signal d_size_ref    : std_logic_vector(TL_SIZE_WIDTH - 1 downto 0);
  signal d_source_dut  : std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
  signal d_source_ref  : std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
  signal d_sink_dut    : std_logic;
  signal d_sink_ref    : std_logic;
  signal d_denied_dut  : std_logic;
  signal d_denied_ref  : std_logic;
  signal d_data_dut    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
  signal d_data_ref    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
  signal d_corrupt_dut : std_logic;
  signal d_corrupt_ref : std_logic;
  signal irq_dut       : std_logic;
  signal irq_ref       : std_logic;
  signal gpio_o_dut    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
  signal gpio_o_ref    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
  signal gpio_oe_dut   : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
  signal gpio_oe_ref   : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);

begin

  clk <= not clk after 5 ns;

  -- Connect the design under test to the bus signals.
  u_dut : entity work.peripheral_osvvm_design
    port map (
      clk       => clk,
      rst_n     => rst_n,
      a_valid   => a_valid,
      a_ready   => a_ready_dut,
      a_opcode  => a_opcode,
      a_param   => a_param,
      a_size    => a_size,
      a_source  => a_source,
      a_address => a_address,
      a_mask    => a_mask,
      a_data    => a_data,
      a_corrupt => a_corrupt,
      d_valid   => d_valid_dut,
      d_ready   => d_ready,
      d_opcode  => d_opcode_dut,
      d_param   => d_param_dut,
      d_size    => d_size_dut,
      d_source  => d_source_dut,
      d_sink    => d_sink_dut,
      d_denied  => d_denied_dut,
      d_data    => d_data_dut,
      d_corrupt => d_corrupt_dut,
      irq_o     => irq_dut,
      gpio_i    => gpio_i,
      gpio_o    => gpio_o_dut,
      gpio_oe   => gpio_oe_dut
    );

  -- Drive the reference with the same inputs as the design under test.
  u_model : entity work.peripheral_osvvm_model
    port map (
      clk       => clk,
      rst_n     => rst_n,
      a_valid   => a_valid,
      a_ready   => a_ready_ref,
      a_opcode  => a_opcode,
      a_param   => a_param,
      a_size    => a_size,
      a_source  => a_source,
      a_address => a_address,
      a_mask    => a_mask,
      a_data    => a_data,
      a_corrupt => a_corrupt,
      d_valid   => d_valid_ref,
      d_ready   => d_ready,
      d_opcode  => d_opcode_ref,
      d_param   => d_param_ref,
      d_size    => d_size_ref,
      d_source  => d_source_ref,
      d_sink    => d_sink_ref,
      d_denied  => d_denied_ref,
      d_data    => d_data_ref,
      d_corrupt => d_corrupt_ref,
      irq_o     => irq_ref,
      gpio_i    => gpio_i,
      gpio_o    => gpio_o_ref,
      gpio_oe   => gpio_oe_ref
    );

  -- Reset both instances and exercise the TileLink interface.
  p_stimulus : process

    -- Coverage counters for this test sequence.
    variable cov : bus_cov_bins_t := init_bus_cov;
    -- Hold the bus in reset before the first transfer.

    procedure reset_bus is
    begin

      rst_n   <= '0';
      a_valid <= '0';
      d_ready <= '1';
      gpio_i  <= (others => '0');
      wait until falling_edge(clk);
      wait until falling_edge(clk);
      rst_n   <= '1';
      wait until falling_edge(clk);

    end procedure reset_bus;

    -- Write selected lanes and check the TileLink response.

    procedure tl_put (
      -- Transfer address and transaction parameters.
      constant ADDR       : in std_logic_vector(TL_ADDR_WIDTH - 1 downto 0);
      constant MASK       : in std_logic_vector(TL_MASK_WIDTH - 1 downto 0);
      constant DATA       : in std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
      constant EXP_DENIED : in std_logic
    ) is
    begin

      wait until falling_edge(clk);
      a_valid   <= '1';
      a_address <= ADDR;
      a_mask    <= MASK;
      a_data    <= DATA;
      a_source  <= x"1";

      if MASK = "1111" then
        a_opcode <= OPCODE_TL_A_PUT_FULL_DATA;
      else
        a_opcode <= OPCODE_TL_A_PUT_PARTIAL_DATA;
      end if;

      wait until rising_edge(clk);

      while a_ready_dut /= '1' loop wait until rising_edge(clk); end loop;

      wait until falling_edge(clk);
      a_valid <= '0';
      wait until rising_edge(clk);

      while d_valid_dut /= '1' loop wait until rising_edge(clk); end loop;

      -- Check the TileLink D_DENIED result against the expected response.
      a_d_denied : assert d_denied_dut = EXP_DENIED and d_denied_ref = EXP_DENIED
        report "TL put denied mismatch" severity failure;
      wait until falling_edge(clk);

    end procedure tl_put;

    -- Read a word and check the TileLink response.

    procedure tl_get (
      -- Transfer address and transaction parameters.
      constant ADDR       : in std_logic_vector(TL_ADDR_WIDTH - 1 downto 0);
      constant EXP_DATA   : in std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
      constant EXP_DENIED : in std_logic
    ) is
    begin

      wait until falling_edge(clk);
      a_valid   <= '1';
      a_opcode  <= OPCODE_TL_A_GET;
      a_address <= ADDR;
      a_mask    <= "1111";
      a_source  <= x"2";
      wait until rising_edge(clk);

      while a_ready_dut /= '1' loop wait until rising_edge(clk); end loop;

      wait until falling_edge(clk);
      a_valid <= '0';
      wait until rising_edge(clk);

      while d_valid_dut /= '1' loop wait until rising_edge(clk); end loop;

      -- Check the TileLink D_DENIED result against the expected response.
      a_d_denied : assert d_denied_dut = EXP_DENIED and d_denied_ref = EXP_DENIED
        report "TL get denied mismatch" severity failure;

      if EXP_DENIED = '0' then
        -- Check the TileLink D_DATA result against the expected response.
        a_d_data : assert d_data_dut = EXP_DATA and d_data_ref = EXP_DATA
          report "TL read data mismatch" severity failure;
      end if;

      wait until falling_edge(clk);

    end procedure tl_get;

  begin

    reset_bus;
    tl_put(x"00000004",
           "1111",
           x"0000FFFF",
           '0');
    tl_put(x"00000008",
           "1111",
           x"12345678",
           '0');
    mark_bus_bin(cov,
                 COV_BIN_REG_WRITE);
    tl_put(x"00000008",
           "0101",
           x"00AA00BB",
           '0');
    mark_bus_bin(cov,
                 COV_BIN_PART_WRITE);
    tl_get(x"00000008",
           x"12AA56BB",
           '0');
    gpio_i <= x"A5A55A5A";

    for k in 0 to 4 loop wait until rising_edge(clk); end loop;

    tl_get(x"0000000C",
           x"A5A55A5A",
           '0');
    -- Compare both pin values and output enables.
    a_gpio_o : assert gpio_o_dut = gpio_o_ref and gpio_oe_dut = gpio_oe_ref
      report "TL GPIO pin mismatch" severity failure;
    mark_bus_bin(cov,
                 COV_BIN_GPIO_IO);
    tl_get(x"00000400",
           x"00000000",
           '1');
    mark_bus_bin(cov,
                 COV_BIN_CORNER);
    -- Every required coverage bin must have at least one hit.
    a_bus_coverage : assert all_bus_bins_covered(cov)
      report "OSVVM TL GPIO coverage incomplete" severity failure;
    report "Peripheral osvvm TL GPIO PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
