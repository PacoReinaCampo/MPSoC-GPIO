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
--              WishBone Bus Interface                        --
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
use work.peripheral_wb_pkg.all;
use work.peripheral_osvvm_design_pkg.all;
use work.peripheral_osvvm_model_pkg.all;

entity peripheral_osvvm_testbench is
end entity peripheral_osvvm_testbench;

architecture test of peripheral_osvvm_testbench is
  signal wb_clk_i  : std_logic := '0';
  signal wb_rst_i  : std_logic := '1';
  signal wb_cyc_i  : std_logic := '0';
  signal wb_adr_i  : std_logic_vector(7 downto 0)  := (others => '0');
  signal wb_dat_i  : std_logic_vector(31 downto 0) := (others => '0');
  signal wb_sel_i  : std_logic_vector(3 downto 0)  := (others => '0');
  signal wb_we_i   : std_logic := '0';
  signal wb_stb_i  : std_logic := '0';
  signal aux_i     : std_logic_vector(31 downto 0) := (others => '0');
  signal ext_pad_i : std_logic_vector(31 downto 0) := (others => '0');

  signal wb_dat_o_dut, wb_dat_o_ref       : std_logic_vector(31 downto 0);
  signal wb_ack_o_dut, wb_ack_o_ref       : std_logic;
  signal wb_err_o_dut, wb_err_o_ref       : std_logic;
  signal wb_inta_o_dut, wb_inta_o_ref     : std_logic;
  signal ext_pad_o_dut, ext_pad_o_ref     : std_logic_vector(31 downto 0);
  signal ext_padoe_o_dut, ext_padoe_o_ref : std_logic_vector(31 downto 0);
begin
  wb_clk_i <= not wb_clk_i after 5 ns;

  dut : entity work.peripheral_osvvm_design
    port map (
      wb_clk_i => wb_clk_i, wb_rst_i => wb_rst_i, wb_cyc_i => wb_cyc_i, wb_adr_i => wb_adr_i,
      wb_dat_i => wb_dat_i, wb_sel_i => wb_sel_i, wb_we_i => wb_we_i, wb_stb_i => wb_stb_i,
      wb_dat_o => wb_dat_o_dut, wb_ack_o => wb_ack_o_dut, wb_err_o => wb_err_o_dut, wb_inta_o => wb_inta_o_dut,
      aux_i => aux_i, ext_pad_i => ext_pad_i, ext_pad_o => ext_pad_o_dut, ext_padoe_o => ext_padoe_o_dut
    );

  model : entity work.peripheral_osvvm_model
    port map (
      wb_clk_i => wb_clk_i, wb_rst_i => wb_rst_i, wb_cyc_i => wb_cyc_i, wb_adr_i => wb_adr_i,
      wb_dat_i => wb_dat_i, wb_sel_i => wb_sel_i, wb_we_i => wb_we_i, wb_stb_i => wb_stb_i,
      wb_dat_o => wb_dat_o_ref, wb_ack_o => wb_ack_o_ref, wb_err_o => wb_err_o_ref, wb_inta_o => wb_inta_o_ref,
      aux_i => aux_i, ext_pad_i => ext_pad_i, ext_pad_o => ext_pad_o_ref, ext_padoe_o => ext_padoe_o_ref
    );

  stimulus : process
    variable cov : bus_cov_bins_t := init_bus_cov;
    procedure reset_bus is
    begin
      wb_rst_i <= '1'; wb_cyc_i <= '0'; wb_stb_i <= '0'; wb_we_i <= '0';
      aux_i <= (others => '0'); ext_pad_i <= (others => '0');
      wait until falling_edge(wb_clk_i);
      wait until falling_edge(wb_clk_i);
      wb_rst_i <= '0';
      wait until falling_edge(wb_clk_i);
    end procedure;

    procedure wb_write(
      constant addr    : in std_logic_vector(7 downto 0);
      constant sel     : in std_logic_vector(3 downto 0);
      constant data    : in std_logic_vector(31 downto 0);
      constant exp_err : in std_logic
    ) is
    begin
      wait until falling_edge(wb_clk_i);
      wb_adr_i <= addr; wb_dat_i <= data; wb_sel_i <= sel; wb_we_i <= WRITING; wb_cyc_i <= '1'; wb_stb_i <= '1';
      wait until rising_edge(wb_clk_i);
      while wb_ack_o_dut = '0' and wb_err_o_dut = '0' loop wait until rising_edge(wb_clk_i); end loop;
      assert wb_err_o_dut = exp_err and wb_err_o_ref = exp_err report "WB write err mismatch" severity failure;
      wait until falling_edge(wb_clk_i);
      wb_cyc_i <= '0'; wb_stb_i <= '0'; wb_we_i <= READING;
    end procedure;

    procedure wb_read(
      constant addr     : in std_logic_vector(7 downto 0);
      constant sel      : in std_logic_vector(3 downto 0);
      constant exp_data : in std_logic_vector(31 downto 0);
      constant exp_err  : in std_logic
    ) is
    begin
      wait until falling_edge(wb_clk_i);
      wb_adr_i <= addr; wb_dat_i <= (others => '0'); wb_sel_i <= sel; wb_we_i <= READING; wb_cyc_i <= '1'; wb_stb_i <= '1';
      wait until rising_edge(wb_clk_i);
      while wb_ack_o_dut = '0' and wb_err_o_dut = '0' loop wait until rising_edge(wb_clk_i); end loop;
      assert wb_err_o_dut = exp_err and wb_err_o_ref = exp_err report "WB read err mismatch" severity failure;
      if exp_err = '0' then
        assert wb_dat_o_dut = exp_data and wb_dat_o_ref = exp_data report "WB read data mismatch" severity failure;
      end if;
      wait until falling_edge(wb_clk_i);
      wb_cyc_i <= '0'; wb_stb_i <= '0';
    end procedure;
  begin
    reset_bus;
    wb_write(x"08", "1111", x"0000FFFF", '0');
    wb_write(x"04", "1111", x"12345678", '0');
    mark_bus_bin(cov, COV_BIN_REG_WRITE);
    wb_read (x"04", "1111", x"12345678", '0');
    mark_bus_bin(cov, COV_BIN_PART_WRITE);
    ext_pad_i <= x"A5A55A5A";
    for k in 0 to 2 loop wait until rising_edge(wb_clk_i); end loop;
    wb_read (x"00", "1111", x"A5A55A5A", '0');
    assert ext_pad_o_dut = ext_pad_o_ref and ext_padoe_o_dut = ext_padoe_o_ref report "WB GPIO pin mismatch" severity failure;
    mark_bus_bin(cov, COV_BIN_GPIO_IO);
    wb_read (x"04", "0001", x"00000000", '1');
    mark_bus_bin(cov, COV_BIN_CORNER);
    assert all_bus_bins_covered(cov) report "OSVVM WB GPIO coverage incomplete" severity failure;
    report "Peripheral osvvm WB GPIO PASS" severity note;
    finish;
    wait;
  end process;
end architecture test;
