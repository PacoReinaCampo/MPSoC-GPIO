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
--              AMBA4 APB-Lite Bus Interface                  --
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
  use work.peripheral_apb4_pkg.all;
  use work.peripheral_osvvm_design_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Compare the APB4 GPIO controller with its reference on the same stimulus.

entity peripheral_osvvm_tb is
end entity peripheral_osvvm_tb;

-- Drive common inputs and check both sets of responses.

architecture test of peripheral_osvvm_tb is

  -- Common APB4 stimulus for both instances.
  signal pclk    : std_logic                                 := '0';
  signal presetn : std_logic                                 := '0';
  signal psel    : std_logic                                 := '0';
  signal penable : std_logic                                 := '0';
  signal paddr   : std_logic_vector(PADDR_SIZE - 1 downto 0) := (others => '0');
  signal pwrite  : std_logic                                 := '0';
  signal pstrb   : std_logic_vector(PSTRB_SIZE - 1 downto 0) := (others => '0');
  signal pwdata  : std_logic_vector(PDATA_SIZE - 1 downto 0) := (others => '0');
  signal gpio_i  : std_logic_vector(PDATA_SIZE - 1 downto 0) := (others => '0');

  -- Paired design and reference outputs for comparison.
  signal prdata_dut  : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal prdata_ref  : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal pready_dut  : std_logic;
  signal pready_ref  : std_logic;
  signal pslverr_dut : std_logic;
  signal pslverr_ref : std_logic;
  signal irq_dut     : std_logic;
  signal irq_ref     : std_logic;
  signal gpio_o_dut  : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal gpio_o_ref  : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal gpio_oe_dut : std_logic_vector(PDATA_SIZE - 1 downto 0);
  signal gpio_oe_ref : std_logic_vector(PDATA_SIZE - 1 downto 0);

begin

  pclk <= not pclk after 5 ns;

  -- Connect the design under test to the bus signals.
  u_dut : entity work.peripheral_osvvm_design
    port map (
      pclk    => pclk,
      presetn => presetn,
      psel    => psel,
      penable => penable,
      paddr   => paddr,
      pwrite  => pwrite,
      pstrb   => pstrb,
      pwdata  => pwdata,
      prdata  => prdata_dut,
      pready  => pready_dut,
      pslverr => pslverr_dut,
      irq_o   => irq_dut,
      gpio_i  => gpio_i,
      gpio_o  => gpio_o_dut,
      gpio_oe => gpio_oe_dut
    );

  -- Drive the reference with the same inputs as the design under test.
  u_model : entity work.peripheral_osvvm_model
    port map (
      pclk    => pclk,
      presetn => presetn,
      psel    => psel,
      penable => penable,
      paddr   => paddr,
      pwrite  => pwrite,
      pstrb   => pstrb,
      pwdata  => pwdata,
      prdata  => prdata_ref,
      pready  => pready_ref,
      pslverr => pslverr_ref,
      irq_o   => irq_ref,
      gpio_i  => gpio_i,
      gpio_o  => gpio_o_ref,
      gpio_oe => gpio_oe_ref
    );

  -- Reset both instances and exercise the APB4 interface.
  p_stimulus : process

    -- Coverage counters for this test sequence.
    variable cov : bus_cov_bins_t := init_bus_cov;
    -- Hold the bus in reset before the first transfer.

    procedure reset_bus is
    begin

      presetn <= '0';
      psel    <= '0';
      penable <= '0';
      pwrite  <= '0';
      paddr   <= (others => '0');
      pwdata  <= (others => '0');
      pstrb   <= (others => '0');
      gpio_i  <= (others => '0');
      wait until falling_edge(pclk);
      wait until falling_edge(pclk);
      presetn <= '1';
      wait until falling_edge(pclk);

    end procedure reset_bus;

    -- Perform one APB4 write transfer.

    procedure apb_write (
      -- Transfer address and transaction parameters.
      constant ADDR : in std_logic_vector(PADDR_SIZE - 1 downto 0);
      constant STRB : in std_logic_vector(PSTRB_SIZE - 1 downto 0);
      constant DATA : in std_logic_vector(PDATA_SIZE - 1 downto 0)
    ) is
    begin

      wait until falling_edge(pclk);
      psel    <= '1';
      penable <= '0';
      pwrite  <= '1';
      paddr   <= ADDR;
      pstrb   <= STRB;
      pwdata  <= DATA;
      wait until rising_edge(pclk);
      wait until falling_edge(pclk);
      penable <= '1';
      wait until rising_edge(pclk);
      -- Check the APB4 PREADY result against the expected response.
      a_pready : assert pready_dut = '1' and pready_ref = '1'
        report "APB4 pready mismatch" severity failure;
      wait until falling_edge(pclk);
      psel    <= '0';
      penable <= '0';
      pwrite  <= '0';

    end procedure apb_write;

    -- Perform one APB4 read and check the returned data.

    procedure apb_read (
      -- Transfer address and transaction parameters.
      constant ADDR     : in std_logic_vector(PADDR_SIZE - 1 downto 0);
      constant EXP_DATA : in std_logic_vector(PDATA_SIZE - 1 downto 0)
    ) is
    begin

      wait until falling_edge(pclk);
      psel    <= '1';
      penable <= '0';
      pwrite  <= '0';
      paddr   <= ADDR;
      pstrb   <= (others => '0');
      wait until rising_edge(pclk);
      wait until falling_edge(pclk);
      penable <= '1';
      wait until rising_edge(pclk);
      -- Check the APB4 PRDATA result against the expected response.
      a_prdata : assert prdata_dut = EXP_DATA and prdata_ref = EXP_DATA
        report "APB4 read data mismatch" severity failure;
      wait until falling_edge(pclk);
      psel    <= '0';
      penable <= '0';

    end procedure apb_read;

  begin

    reset_bus;
    apb_write(x"00000001",
              "1111",
              x"0000FFFF");
    apb_write(x"00000002",
              "1111",
              x"12345678");
    mark_bus_bin(cov,
                 COV_BIN_REG_WRITE);
    apb_write(x"00000002",
              "0101",
              x"00AA00BB");
    mark_bus_bin(cov,
                 COV_BIN_PART_WRITE);
    apb_read (x"00000002",
              x"12AA56BB");
    gpio_i <= x"A5A55A5A";

    for k in 0 to 4 loop wait until rising_edge(pclk); end loop;

    apb_read (x"00000003",
              x"A5A55A5A");
    -- Compare both pin values and output enables.
    a_gpio_o : assert gpio_o_dut = gpio_o_ref and gpio_oe_dut = gpio_oe_ref
      report "APB4 GPIO pin mismatch" severity failure;
    mark_bus_bin(cov,
                 COV_BIN_GPIO_IO);
    apb_read (x"0000000F",
              x"00000000");
    mark_bus_bin(cov,
                 COV_BIN_CORNER);
    -- Every required coverage bin must have at least one hit.
    a_bus_coverage : assert all_bus_bins_covered(cov)
      report "OSVVM APB4 GPIO coverage incomplete" severity failure;
    report "Peripheral osvvm APB4 GPIO PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
