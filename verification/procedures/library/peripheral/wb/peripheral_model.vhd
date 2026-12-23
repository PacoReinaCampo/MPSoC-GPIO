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
--              Procedures PERIPHERAL GPIO Reference Model    --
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

-- Publish the Wishbone GPIO controller reference interface.
package peripheral_types_model_pkg is

  component peripheral_types_model is
    port (
      -- Wishbone clock, reset and bus signals.
      wb_clk_i    : in    std_logic;
      wb_rst_i    : in    std_logic;
      wb_cyc_i    : in    std_logic;
      wb_adr_i    : in    std_logic_vector(7 downto 0);
      wb_dat_i    : in    std_logic_vector(31 downto 0);
      wb_sel_i    : in    std_logic_vector(3 downto 0);
      wb_we_i     : in    std_logic;
      wb_stb_i    : in    std_logic;
      wb_dat_o    : out   std_logic_vector(31 downto 0);
      wb_ack_o    : out   std_logic;
      wb_err_o    : out   std_logic;
      wb_inta_o   : out   std_logic;
      aux_i       : in    std_logic_vector(31 downto 0);
      ext_pad_i   : in    std_logic_vector(31 downto 0);
      ext_pad_o   : out   std_logic_vector(31 downto 0);
      ext_padoe_o : out   std_logic_vector(31 downto 0)
    );
  end component peripheral_types_model;

  -- Compare the Wishbone results against the expected values.

  procedure check_gpio_word (
    -- Diagnostic context and values to compare.
    constant LABEL_S : in string;
    constant DUT_VAL : in std_logic_vector(31 downto 0);
    constant REF_VAL : in std_logic_vector(31 downto 0);
    constant EXP_VAL : in std_logic_vector(31 downto 0)
  );

end package peripheral_types_model_pkg;

-- Implement the shared Wishbone verification helpers.

package body peripheral_types_model_pkg is

  -- Compare the Wishbone results against the expected values.

  procedure check_gpio_word (
    -- Diagnostic context and values to compare.
    constant LABEL_S : in string;
    constant DUT_VAL : in std_logic_vector(31 downto 0);
    constant REF_VAL : in std_logic_vector(31 downto 0);
    constant EXP_VAL : in std_logic_vector(31 downto 0)
  ) is
  begin

    -- Check the Wishbone VAL result against the expected response.
    a_dut_val : assert DUT_VAL = EXP_VAL and REF_VAL = EXP_VAL
      report "WB GPIO mismatch in " & LABEL_S &
             " dut=" & to_hstring(DUT_VAL) & " exp=" & to_hstring(EXP_VAL)
      severity failure;

  end procedure check_gpio_word;

end package body peripheral_types_model_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_wb_pkg.all;

-- Provide reference outputs for the Wishbone GPIO controller checks.

entity peripheral_types_model is
  port (
    -- Wishbone clock, reset and bus signals.
    wb_clk_i    : in    std_logic;
    wb_rst_i    : in    std_logic;
    wb_cyc_i    : in    std_logic;
    wb_adr_i    : in    std_logic_vector(7 downto 0);
    wb_dat_i    : in    std_logic_vector(31 downto 0);
    wb_sel_i    : in    std_logic_vector(3 downto 0);
    wb_we_i     : in    std_logic;
    wb_stb_i    : in    std_logic;
    wb_dat_o    : out   std_logic_vector(31 downto 0);
    wb_ack_o    : out   std_logic;
    wb_err_o    : out   std_logic;
    wb_inta_o   : out   std_logic;
    aux_i       : in    std_logic_vector(31 downto 0);
    ext_pad_i   : in    std_logic_vector(31 downto 0);
    ext_pad_o   : out   std_logic_vector(31 downto 0);
    ext_padoe_o : out   std_logic_vector(31 downto 0)
  );
end entity peripheral_types_model;

-- Reuse the GPIO core as the reference with matching bus widths.

architecture rtl of peripheral_types_model is

begin

  -- Use a second GPIO core to generate the reference response.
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
