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
--              TileLink TL-UL Bus Interface                  --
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
  use work.peripheral_tl_pkg.all;

-- Static TileLink initiator for bus integration.

entity peripheral_bfm_master_tl is
  generic (
    -- TileLink interface dimensions in bits.
    ADDR_WIDTH   : integer := 32;
    DATA_WIDTH   : integer := 32;
    MASK_WIDTH   : integer := 4;
    SIZE_WIDTH   : integer := 2;
    SOURCE_WIDTH : integer := 4
  );
  port (
    -- TileLink clock, reset and transfer signals.
    clk       : in    std_logic;
    rst_n     : in    std_logic;
    a_valid   : out   std_logic;
    a_ready   : in    std_logic;
    a_opcode  : out   std_logic_vector(2 downto 0);
    a_param   : out   std_logic_vector(2 downto 0);
    a_size    : out   std_logic_vector(SIZE_WIDTH - 1 downto 0);
    a_source  : out   std_logic_vector(SOURCE_WIDTH - 1 downto 0);
    a_address : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    a_mask    : out   std_logic_vector(MASK_WIDTH - 1 downto 0);
    a_data    : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
    a_corrupt : out   std_logic;
    d_valid   : in    std_logic;
    d_ready   : out   std_logic;
    d_opcode  : in    std_logic_vector(2 downto 0);
    d_param   : in    std_logic_vector(1 downto 0);
    d_size    : in    std_logic_vector(SIZE_WIDTH - 1 downto 0);
    d_source  : in    std_logic_vector(SOURCE_WIDTH - 1 downto 0);
    d_sink    : in    std_logic;
    d_denied  : in    std_logic;
    d_data    : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    d_corrupt : in    std_logic
  );
end entity peripheral_bfm_master_tl;

-- Tie the bus outputs to fixed levels without issuing transactions.

architecture rtl of peripheral_bfm_master_tl is

begin

  a_valid   <= '0';
  a_opcode  <= (others => '0');
  a_param   <= (others => '0');
  a_size    <= (others => '0');
  a_source  <= (others => '0');
  a_address <= (others => '0');
  a_mask    <= (others => '0');
  a_data    <= (others => '0');
  a_corrupt <= '0';
  d_ready   <= '0';

end architecture rtl;
