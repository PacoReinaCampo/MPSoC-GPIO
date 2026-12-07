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
--              BackBone Bus Interface                        --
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
use work.peripheral_bb_pkg.all;
use work.peripheral_osvvm_design_pkg.all;
use work.peripheral_osvvm_model_pkg.all;

entity peripheral_osvvm_testbench is
end entity peripheral_osvvm_testbench;

architecture test of peripheral_osvvm_testbench is
  signal mclk     : std_logic := '0';
  signal puc_rst  : std_logic := '1';
  signal per_addr : std_logic_vector(13 downto 0) := (others => '0');
  signal per_din  : std_logic_vector(15 downto 0) := (others => '0');
  signal per_en   : std_logic := '0';
  signal per_we   : std_logic_vector(1 downto 0)  := (others => '0');
  signal p1_din, p2_din, p3_din, p4_din, p5_din, p6_din : std_logic_vector(7 downto 0) := (others => '0');

  signal per_dout_dut, per_dout_ref : std_logic_vector(15 downto 0);
  signal p1_dout_dut, p1_dout_ref, p1_dout_en_dut, p1_dout_en_ref, p1_sel_dut, p1_sel_ref : std_logic_vector(7 downto 0);
  signal p2_dout_dut, p2_dout_ref, p2_dout_en_dut, p2_dout_en_ref, p2_sel_dut, p2_sel_ref : std_logic_vector(7 downto 0);
  signal p3_dout_dut, p3_dout_ref, p3_dout_en_dut, p3_dout_en_ref, p3_sel_dut, p3_sel_ref : std_logic_vector(7 downto 0);
  signal p4_dout_dut, p4_dout_ref, p4_dout_en_dut, p4_dout_en_ref, p4_sel_dut, p4_sel_ref : std_logic_vector(7 downto 0);
  signal p5_dout_dut, p5_dout_ref, p5_dout_en_dut, p5_dout_en_ref, p5_sel_dut, p5_sel_ref : std_logic_vector(7 downto 0);
  signal p6_dout_dut, p6_dout_ref, p6_dout_en_dut, p6_dout_en_ref, p6_sel_dut, p6_sel_ref : std_logic_vector(7 downto 0);
  signal p1dir_dut, p1dir_ref, p1ifg_dut, p1ifg_ref : std_logic_vector(7 downto 0);
  signal irq_port1_dut, irq_port1_ref, irq_port2_dut, irq_port2_ref : std_logic;
begin
  mclk <= not mclk after 5 ns;

  dut : entity work.peripheral_osvvm_design
    port map (
      mclk => mclk, puc_rst => puc_rst, per_addr => per_addr, per_din => per_din,
      per_en => per_en, per_we => per_we, per_dout => per_dout_dut,
      p1_din => p1_din, p2_din => p2_din, p3_din => p3_din, p4_din => p4_din, p5_din => p5_din, p6_din => p6_din,
      p1_dout => p1_dout_dut, p1_dout_en => p1_dout_en_dut, p1_sel => p1_sel_dut,
      p2_dout => p2_dout_dut, p2_dout_en => p2_dout_en_dut, p2_sel => p2_sel_dut,
      p3_dout => p3_dout_dut, p3_dout_en => p3_dout_en_dut, p3_sel => p3_sel_dut,
      p4_dout => p4_dout_dut, p4_dout_en => p4_dout_en_dut, p4_sel => p4_sel_dut,
      p5_dout => p5_dout_dut, p5_dout_en => p5_dout_en_dut, p5_sel => p5_sel_dut,
      p6_dout => p6_dout_dut, p6_dout_en => p6_dout_en_dut, p6_sel => p6_sel_dut,
      p1dir => p1dir_dut, p1ifg => p1ifg_dut, irq_port1 => irq_port1_dut, irq_port2 => irq_port2_dut
    );

  model : entity work.peripheral_osvvm_model
    port map (
      mclk => mclk, puc_rst => puc_rst, per_addr => per_addr, per_din => per_din,
      per_en => per_en, per_we => per_we, per_dout => per_dout_ref,
      p1_din => p1_din, p2_din => p2_din, p3_din => p3_din, p4_din => p4_din, p5_din => p5_din, p6_din => p6_din,
      p1_dout => p1_dout_ref, p1_dout_en => p1_dout_en_ref, p1_sel => p1_sel_ref,
      p2_dout => p2_dout_ref, p2_dout_en => p2_dout_en_ref, p2_sel => p2_sel_ref,
      p3_dout => p3_dout_ref, p3_dout_en => p3_dout_en_ref, p3_sel => p3_sel_ref,
      p4_dout => p4_dout_ref, p4_dout_en => p4_dout_en_ref, p4_sel => p4_sel_ref,
      p5_dout => p5_dout_ref, p5_dout_en => p5_dout_en_ref, p5_sel => p5_sel_ref,
      p6_dout => p6_dout_ref, p6_dout_en => p6_dout_en_ref, p6_sel => p6_sel_ref,
      p1dir => p1dir_ref, p1ifg => p1ifg_ref, irq_port1 => irq_port1_ref, irq_port2 => irq_port2_ref
    );

  stimulus : process
    variable cov : bus_cov_bins_t := init_bus_cov;
    procedure reset_bus is
    begin
      puc_rst <= '1'; per_en <= '0'; per_we <= "00"; per_addr <= (others => '0'); per_din <= (others => '0');
      p1_din <= (others => '0');
      wait until falling_edge(mclk);
      wait until falling_edge(mclk);
      puc_rst <= '0';
      wait until falling_edge(mclk);
    end procedure;

    procedure bb_write(
      constant addr : in std_logic_vector(13 downto 0);
      constant we   : in std_logic_vector(1 downto 0);
      constant data : in std_logic_vector(15 downto 0)
    ) is
    begin
      wait until falling_edge(mclk);
      per_en <= '1'; per_we <= we; per_addr <= addr; per_din <= data;
      wait until rising_edge(mclk);
      wait until falling_edge(mclk);
      per_en <= '0'; per_we <= "00";
    end procedure;

    procedure bb_read(
      constant addr     : in std_logic_vector(13 downto 0);
      constant exp_data : in std_logic_vector(15 downto 0)
    ) is
    begin
      wait until falling_edge(mclk);
      per_en <= '1'; per_we <= "00"; per_addr <= addr;
      wait until rising_edge(mclk);
      assert per_dout_dut = exp_data and per_dout_ref = exp_data report "BB read mismatch" severity failure;
      wait until falling_edge(mclk);
      per_en <= '0';
    end procedure;
  begin
    reset_bus;
    bb_write("00000000010000", "10", x"A500");
    bb_write("00000000010001", "01", x"00FF");
    mark_bus_bin(cov, COV_BIN_REG_WRITE);
    bb_write("00000000010011", "01", x"003C");
    mark_bus_bin(cov, COV_BIN_PART_WRITE);
    bb_read ("00000000010000", x"A500");
    p1_din <= x"5A";
    for k in 0 to 3 loop wait until rising_edge(mclk); end loop;
    bb_read ("00000000010000", x"A55A");
    assert p1_dout_dut = p1_dout_ref and p1_dout_en_dut = p1_dout_en_ref report "BB GPIO pin mismatch" severity failure;
    mark_bus_bin(cov, COV_BIN_GPIO_IO);
    bb_read ("00000000000000", x"0000");
    mark_bus_bin(cov, COV_BIN_CORNER);
    assert all_bus_bins_covered(cov) report "OSVVM BB GPIO coverage incomplete" severity failure;
    report "Peripheral osvvm BB GPIO PASS" severity note;
    finish;
    wait;
  end process;
end architecture test;
