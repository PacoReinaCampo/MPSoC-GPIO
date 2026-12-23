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
--              AMBA4 AHB-Lite Bus Interface                  --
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
  use work.peripheral_ahb4_pkg.all;

-- Static AHB4 initiator for bus integration.

entity peripheral_bfm_master_ahb4 is
  generic (
    -- AHB4 interface dimensions in bits.
    HADDR_SIZE : integer := 32;
    HDATA_SIZE : integer := 32
  );
  port (
    -- AHB4 clock, active-low reset and bus signals.
    hresetn   : in    std_logic;
    hclk      : in    std_logic;
    hsel      : out   std_logic;
    haddr     : out   std_logic_vector(HADDR_SIZE - 1 downto 0);
    hwdata    : out   std_logic_vector(HDATA_SIZE - 1 downto 0);
    hrdata    : in    std_logic_vector(HDATA_SIZE - 1 downto 0);
    hwrite    : out   std_logic;
    hsize     : out   std_logic_vector(2 downto 0);
    hburst    : out   std_logic_vector(2 downto 0);
    hprot     : out   std_logic_vector(3 downto 0);
    htrans    : out   std_logic_vector(1 downto 0);
    hmastlock : out   std_logic;
    hready    : in    std_logic;
    hresp     : in    std_logic
  );
end entity peripheral_bfm_master_ahb4;

-- Tie the bus outputs to fixed levels without issuing transactions.

architecture rtl of peripheral_bfm_master_ahb4 is

begin

  hsel      <= '0';
  haddr     <= (others => '0');
  hwdata    <= (others => '0');
  hwrite    <= '0';
  hsize     <= (others => '0');
  hburst    <= (others => '0');
  hprot     <= (others => '0');
  htrans    <= (others => '0');
  hmastlock <= '0';

end architecture rtl;
