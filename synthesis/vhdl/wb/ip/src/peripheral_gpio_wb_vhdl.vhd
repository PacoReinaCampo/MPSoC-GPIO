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
--              Network on Chip for MPSoC                                     --
--              Wishbone Bus Interface                                        --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2018-2026 by the author(s)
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

entity peripheral_gpio_wb_vhdl is
  port (
    -- Common and peripheral signals
    wb_clk_i                  : in  std_logic;
    wb_rst_i                  : in  std_logic;
    wb_inta_o                 : out std_logic;
    aux_i                     : in  std_logic_vector(31 downto 0);
    ext_pad_i                 : in  std_logic_vector(31 downto 0);
    ext_pad_o                 : out std_logic_vector(31 downto 0);
    ext_padoe_o               : out std_logic_vector(31 downto 0);

    -- Wishbone slave interface
    s_wb_cyc                  : in  std_logic;
    s_wb_adr                  : in  std_logic_vector(7 downto 0);
    s_wb_dat_mosi             : in  std_logic_vector(31 downto 0);
    s_wb_sel                  : in  std_logic_vector(3 downto 0);
    s_wb_we                   : in  std_logic;
    s_wb_stb                  : in  std_logic;
    s_wb_dat_miso             : out std_logic_vector(31 downto 0);
    s_wb_ack                  : out std_logic;
    s_wb_err                  : out std_logic
  );
end entity peripheral_gpio_wb_vhdl;

architecture rtl of peripheral_gpio_wb_vhdl is
begin

  u_peripheral : entity work.peripheral_gpio_wb
    port map (
      wb_clk_i                  => wb_clk_i,
      wb_rst_i                  => wb_rst_i,
      wb_cyc_i                  => s_wb_cyc,
      wb_adr_i                  => s_wb_adr,
      wb_dat_i                  => s_wb_dat_mosi,
      wb_sel_i                  => s_wb_sel,
      wb_we_i                   => s_wb_we,
      wb_stb_i                  => s_wb_stb,
      wb_dat_o                  => s_wb_dat_miso,
      wb_ack_o                  => s_wb_ack,
      wb_err_o                  => s_wb_err,
      wb_inta_o                 => wb_inta_o,
      aux_i                     => aux_i,
      ext_pad_i                 => ext_pad_i,
      ext_pad_o                 => ext_pad_o,
      ext_padoe_o               => ext_padoe_o
    );

end architecture rtl;
