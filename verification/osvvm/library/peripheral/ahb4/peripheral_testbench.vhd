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
--              AMBA4 AHB-Lite Bus Interface                  --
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
  use work.peripheral_ahb4_pkg.all;
  use work.peripheral_osvvm_design_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Compare the AHB4 GPIO controller with its reference on the same stimulus.

entity peripheral_osvvm_tb is
end entity peripheral_osvvm_tb;

-- Drive common inputs and check both sets of responses.

architecture test of peripheral_osvvm_tb is

  -- Common AHB4 stimulus for both instances.
  signal hclk      : std_logic                     := '0';
  signal hresetn   : std_logic                     := '0';
  signal hsel      : std_logic                     := '0';
  signal haddr     : std_logic_vector(31 downto 0) := (others => '0');
  signal hwdata    : std_logic_vector(31 downto 0) := (others => '0');
  signal hwrite    : std_logic                     := '0';
  signal hsize     : std_logic_vector(2 downto 0)  := HSIZE_WORD;
  signal hburst    : std_logic_vector(2 downto 0)  := HBURST_SINGLE;
  signal hprot     : std_logic_vector(3 downto 0)  := HPROT_DATA;
  signal htrans    : std_logic_vector(1 downto 0)  := HTRANS_IDLE;
  signal hmastlock : std_logic                     := '0';
  signal hready    : std_logic                     := '1';
  signal gpio_i    : std_logic_vector(31 downto 0) := (others => '0');

  -- Paired design and reference outputs for comparison.
  signal hrdata_dut    : std_logic_vector(31 downto 0);
  signal hrdata_ref    : std_logic_vector(31 downto 0);
  signal hreadyout_dut : std_logic;
  signal hreadyout_ref : std_logic;
  signal hresp_dut     : std_logic;
  signal hresp_ref     : std_logic;
  signal irq_dut       : std_logic;
  signal irq_ref       : std_logic;
  signal gpio_o_dut    : std_logic_vector(31 downto 0);
  signal gpio_o_ref    : std_logic_vector(31 downto 0);
  signal gpio_oe_dut   : std_logic_vector(31 downto 0);
  signal gpio_oe_ref   : std_logic_vector(31 downto 0);

begin

  hclk   <= not hclk after 5 ns;
  hready <= hreadyout_dut;

  -- Connect the design under test to the bus signals.
  u_dut : entity work.peripheral_osvvm_design
    port map (
      hclk      => hclk,
      hresetn   => hresetn,
      hsel      => hsel,
      haddr     => haddr,
      hwdata    => hwdata,
      hwrite    => hwrite,
      hsize     => hsize,
      hburst    => hburst,
      hprot     => hprot,
      htrans    => htrans,
      hmastlock => hmastlock,
      hready    => hready,
      hrdata    => hrdata_dut,
      hreadyout => hreadyout_dut,
      hresp     => hresp_dut,
      irq_o     => irq_dut,
      gpio_i    => gpio_i,
      gpio_o    => gpio_o_dut,
      gpio_oe   => gpio_oe_dut
    );

  -- Drive the reference with the same inputs as the design under test.
  u_model : entity work.peripheral_osvvm_model
    port map (
      hclk      => hclk,
      hresetn   => hresetn,
      hsel      => hsel,
      haddr     => haddr,
      hwdata    => hwdata,
      hwrite    => hwrite,
      hsize     => hsize,
      hburst    => hburst,
      hprot     => hprot,
      htrans    => htrans,
      hmastlock => hmastlock,
      hready    => hready,
      hrdata    => hrdata_ref,
      hreadyout => hreadyout_ref,
      hresp     => hresp_ref,
      irq_o     => irq_ref,
      gpio_i    => gpio_i,
      gpio_o    => gpio_o_ref,
      gpio_oe   => gpio_oe_ref
    );

  -- Reset both instances and exercise the AHB4 interface.
  p_stimulus : process

    -- Coverage counters for this test sequence.
    variable cov : bus_cov_bins_t := init_bus_cov;
    -- Hold the bus in reset before the first transfer.

    procedure reset_bus is
    begin

      hresetn <= '0';
      hsel    <= '0';
      htrans  <= HTRANS_IDLE;
      hwrite  <= '0';
      haddr   <= (others => '0');
      hwdata  <= (others => '0');
      hsize   <= HSIZE_WORD;
      gpio_i  <= (others => '0');
      wait until falling_edge(hclk);
      wait until falling_edge(hclk);
      hresetn <= '1';
      wait until falling_edge(hclk);

    end procedure reset_bus;

    -- Perform one AHB4 write transfer.

    procedure ahb_write (
      -- Transfer address and transaction parameters.
      constant ADDR     : in std_logic_vector(31 downto 0);
      constant SIZE     : in std_logic_vector(2 downto 0);
      constant DATA     : in std_logic_vector(31 downto 0);
      constant EXP_RESP : in std_logic
    ) is
    begin

      wait until falling_edge(hclk);
      hsel   <= '1';
      htrans <= HTRANS_NONSEQ;
      hwrite <= '1';
      haddr  <= ADDR;
      hsize  <= SIZE;
      wait until rising_edge(hclk);
      wait until falling_edge(hclk);
      hsel   <= '0';
      htrans <= HTRANS_IDLE;
      hwrite <= '0';
      hwdata <= DATA;
      wait until rising_edge(hclk);

      while hreadyout_dut /= '1' loop

        -- Check the AHB4 HREADYOUT result against the expected response.
        a_hreadyout : assert hreadyout_dut = hreadyout_ref
          report "AHB4 hreadyout mismatch" severity failure;
        wait until rising_edge(hclk);

      end loop;

      -- Check the AHB4 HRESP result against the expected response.
      a_hresp : assert hresp_dut = EXP_RESP and hresp_ref = EXP_RESP
        report "AHB4 write resp mismatch" severity failure;
      wait until falling_edge(hclk);

    end procedure ahb_write;

    -- Perform one AHB4 read and check the returned data.

    procedure ahb_read (
      -- Transfer address and transaction parameters.
      constant ADDR     : in std_logic_vector(31 downto 0);
      constant SIZE     : in std_logic_vector(2 downto 0);
      constant EXP_DATA : in std_logic_vector(31 downto 0);
      constant EXP_RESP : in std_logic
    ) is
    begin

      wait until falling_edge(hclk);
      hsel   <= '1';
      htrans <= HTRANS_NONSEQ;
      hwrite <= '0';
      haddr  <= ADDR;
      hsize  <= SIZE;
      wait until rising_edge(hclk);
      wait until falling_edge(hclk);
      hsel   <= '0';
      htrans <= HTRANS_IDLE;
      wait until rising_edge(hclk);

      while hreadyout_dut /= '1' loop

        -- Check the AHB4 HREADYOUT result against the expected response.
        a_hreadyout : assert hreadyout_dut = hreadyout_ref
          report "AHB4 hreadyout mismatch" severity failure;
        wait until rising_edge(hclk);

      end loop;

      -- Check the AHB4 HRESP result against the expected response.
      a_hresp : assert hresp_dut = EXP_RESP and hresp_ref = EXP_RESP
        report "AHB4 read resp mismatch" severity failure;

      if EXP_RESP = HRESP_OKAY then
        -- Check the AHB4 HRDATA result against the expected response.
        a_hrdata : assert hrdata_dut = EXP_DATA and hrdata_ref = EXP_DATA
          report "AHB4 read data mismatch" severity failure;
      end if;

      wait until falling_edge(hclk);

    end procedure ahb_read;

  begin

    reset_bus;
    ahb_write(x"00000004",
              HSIZE_WORD,
              x"0000FFFF",
              HRESP_OKAY);
    ahb_write(x"00000008",
              HSIZE_WORD,
              x"12345678",
              HRESP_OKAY);
    mark_bus_bin(cov,
                 COV_BIN_REG_WRITE);
    ahb_write(x"00000009",
              HSIZE_BYTE,
              x"0000EF00",
              HRESP_OKAY);
    mark_bus_bin(cov,
                 COV_BIN_PART_WRITE);
    ahb_read (x"00000008",
              HSIZE_WORD,
              x"1234EF78",
              HRESP_OKAY);
    gpio_i <= x"A5A55A5A";

    for k in 0 to 4 loop wait until rising_edge(hclk); end loop;

    ahb_read (x"0000000C",
              HSIZE_WORD,
              x"A5A55A5A",
              HRESP_OKAY);
    -- Compare both pin values and output enables.
    a_gpio_o : assert gpio_o_dut = gpio_o_ref and gpio_oe_dut = gpio_oe_ref
      report "AHB4 GPIO pin mismatch" severity failure;
    mark_bus_bin(cov,
                 COV_BIN_GPIO_IO);
    ahb_read (x"00000400",
              HSIZE_WORD,
              x"00000000",
              HRESP_ERROR);
    mark_bus_bin(cov,
                 COV_BIN_CORNER);
    -- Every required coverage bin must have at least one hit.
    a_bus_coverage : assert all_bus_bins_covered(cov)
      report "OSVVM AHB4 GPIO coverage incomplete" severity failure;
    report "Peripheral osvvm AHB4 GPIO PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
