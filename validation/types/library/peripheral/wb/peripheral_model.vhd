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
--              Types PERIPHERAL GPIO Reference Model         --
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
use work.peripheral_wb_pkg.all;

package peripheral_types_model_pkg is

  component peripheral_types_model is
    port (
    wb_clk_i    : in  std_logic;
    wb_rst_i    : in  std_logic;
    wb_cyc_i    : in  std_logic;
    wb_adr_i    : in  std_logic_vector(7 downto 0);
    wb_dat_i    : in  std_logic_vector(31 downto 0);
    wb_sel_i    : in  std_logic_vector(3 downto 0);
    wb_we_i     : in  std_logic;
    wb_stb_i    : in  std_logic;
    wb_dat_o    : out std_logic_vector(31 downto 0);
    wb_ack_o    : out std_logic;
    wb_err_o    : out std_logic;
    wb_inta_o   : out std_logic;
    aux_i       : in  std_logic_vector(31 downto 0);
    ext_pad_i   : in  std_logic_vector(31 downto 0);
    ext_pad_o   : out std_logic_vector(31 downto 0);
    ext_padoe_o : out std_logic_vector(31 downto 0)
    );
  end component peripheral_types_model;

  type bus_tx_t is record
    is_write : boolean;
    addr     : std_logic_vector(7 downto 0);
    sel      : std_logic_vector(3 downto 0);
    wdata    : std_logic_vector(31 downto 0);
    exp_data : std_logic_vector(31 downto 0);
    exp_err  : std_logic;
  end record;
  type bus_cases_t is array (natural range <>) of bus_tx_t;

  constant BUS_TEST_VECTOR : bus_cases_t(0 to 5) := (
    (true,  x"08", "1111", x"0000FFFF", x"00000000", '0'),  -- RGPIO_OE
    (true,  x"04", "1111", x"12345678", x"00000000", '0'),  -- RGPIO_OUT
    (false, x"04", "1111", x"00000000", x"12345678", '0'),  -- Read RGPIO_OUT
    (false, x"08", "1111", x"00000000", x"0000FFFF", '0'),  -- Read RGPIO_OE
    (true,  x"18", "1111", x"00000001", x"00000000", '0'),  -- RGPIO_CTRL
    (false, x"04", "0001", x"00000000", x"00000000", '1')   -- Strict 32b error
  );

end package peripheral_types_model_pkg;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.peripheral_wb_pkg.all;

entity peripheral_types_model is
  port (
    wb_clk_i    : in  std_logic;
    wb_rst_i    : in  std_logic;
    wb_cyc_i    : in  std_logic;
    wb_adr_i    : in  std_logic_vector(7 downto 0);
    wb_dat_i    : in  std_logic_vector(31 downto 0);
    wb_sel_i    : in  std_logic_vector(3 downto 0);
    wb_we_i     : in  std_logic;
    wb_stb_i    : in  std_logic;
    wb_dat_o    : out std_logic_vector(31 downto 0);
    wb_ack_o    : out std_logic;
    wb_err_o    : out std_logic;
    wb_inta_o   : out std_logic;
    aux_i       : in  std_logic_vector(31 downto 0);
    ext_pad_i   : in  std_logic_vector(31 downto 0);
    ext_pad_o   : out std_logic_vector(31 downto 0);
    ext_padoe_o : out std_logic_vector(31 downto 0)
  );
end entity peripheral_types_model;

architecture rtl of peripheral_types_model is
  -- Reference behavioural model mirroring peripheral_gpio_wb
begin
  u_ref : entity work.peripheral_gpio_wb
    generic map (
      WB_DATA_WIDTH         => 32,
      WB_ADDR_WIDTH         => 8,
      GPIO_WIDTH            => 32,
      USE_IO_PAD_CLK        => "DISABLED",
      REGISTER_GPIO_OUTPUTS => "DISABLED",
      REGISTER_GPIO_INPUTS  => "DISABLED"
    )
    port map (
      wb_clk_i    => wb_clk_i,
      wb_rst_i    => wb_rst_i,
      wb_cyc_i    => wb_cyc_i,
      wb_adr_i    => wb_adr_i,
      wb_dat_i    => wb_dat_i,
      wb_sel_i    => wb_sel_i,
      wb_we_i     => wb_we_i,
      wb_stb_i    => wb_stb_i,
      wb_dat_o    => wb_dat_o,
      wb_ack_o    => wb_ack_o,
      wb_err_o    => wb_err_o,
      wb_inta_o   => wb_inta_o,
      aux_i       => aux_i,
      ext_pad_i   => ext_pad_i,
      ext_pad_o   => ext_pad_o,
      ext_padoe_o => ext_padoe_o
    );
end architecture rtl;
