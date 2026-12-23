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
--              Peripheral-BFM for MPSoC                                      --
--              Bus Functional Model for MPSoC                                --
--              WishBone Bus Interface                        --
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
  use work.peripheral_wb_pkg.all;

-- Static Wishbone initiator for bus integration.

entity peripheral_bfm_master_wb is
  generic (
    -- Wishbone interface dimensions in bits.
    WB_ADDR_WIDTH : integer := 32;
    WB_DATA_WIDTH : integer := 32;
    WB_SEL_WIDTH  : integer := 4
  );
  port (
    -- Wishbone clock, reset and bus signals.
    wb_clk_i : in    std_logic;
    wb_rst_i : in    std_logic;
    wb_adr_i : out   std_logic_vector(WB_ADDR_WIDTH - 1 downto 0);
    wb_dat_i : out   std_logic_vector(WB_DATA_WIDTH - 1 downto 0);
    wb_sel_i : out   std_logic_vector(WB_SEL_WIDTH - 1 downto 0);
    wb_we_i  : out   std_logic;
    wb_cyc_i : out   std_logic;
    wb_stb_i : out   std_logic;
    wb_cti_i : out   std_logic_vector(2 downto 0);
    wb_bte_i : out   std_logic_vector(1 downto 0);
    wb_dat_o : in    std_logic_vector(WB_DATA_WIDTH - 1 downto 0);
    wb_ack_o : in    std_logic;
    wb_err_o : in    std_logic;
    wb_rty_o : in    std_logic
  );
end entity peripheral_bfm_master_wb;

-- Tie the bus outputs to fixed levels without issuing transactions.

architecture rtl of peripheral_bfm_master_wb is

begin

  wb_adr_i <= (others => '0');
  wb_dat_i <= (others => '0');
  wb_sel_i <= (others => '0');
  wb_we_i  <= '0';
  wb_cyc_i <= '0';
  wb_stb_i <= '0';
  wb_cti_i <= (others => '0');
  wb_bte_i <= (others => '0');

end architecture rtl;
