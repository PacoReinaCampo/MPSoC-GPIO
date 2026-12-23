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
--              AMBA4 AXI4 Bus Interface                      --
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
  use work.peripheral_axi4_pkg.all;

-- Static AXI4 initiator for bus integration.

entity peripheral_bfm_master_axi4 is
  generic (
    -- AXI4 interface dimensions in bits.
    ID_WIDTH   : integer := 4;
    ADDR_WIDTH : integer := 32;
    DATA_WIDTH : integer := 32;
    STRB_WIDTH : integer := 4
  );
  port (
    -- AXI4 clock, active-low reset and bus signals.
    aclk     : in    std_logic;
    aresetn  : in    std_logic;
    awid     : out   std_logic_vector(ID_WIDTH - 1 downto 0);
    awaddr   : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    awlen    : out   std_logic_vector(7 downto 0);
    awsize   : out   std_logic_vector(2 downto 0);
    awburst  : out   std_logic_vector(1 downto 0);
    awlock   : out   std_logic;
    awcache  : out   std_logic_vector(3 downto 0);
    awprot   : out   std_logic_vector(2 downto 0);
    awqos    : out   std_logic_vector(3 downto 0);
    awregion : out   std_logic_vector(3 downto 0);
    awvalid  : out   std_logic;
    awready  : in    std_logic;
    wdata    : out   std_logic_vector(DATA_WIDTH - 1 downto 0);
    wstrb    : out   std_logic_vector(STRB_WIDTH - 1 downto 0);
    wlast    : out   std_logic;
    wvalid   : out   std_logic;
    wready   : in    std_logic;
    bid      : in    std_logic_vector(ID_WIDTH - 1 downto 0);
    bresp    : in    std_logic_vector(1 downto 0);
    bvalid   : in    std_logic;
    bready   : out   std_logic;
    arid     : out   std_logic_vector(ID_WIDTH - 1 downto 0);
    araddr   : out   std_logic_vector(ADDR_WIDTH - 1 downto 0);
    arlen    : out   std_logic_vector(7 downto 0);
    arsize   : out   std_logic_vector(2 downto 0);
    arburst  : out   std_logic_vector(1 downto 0);
    arlock   : out   std_logic;
    arcache  : out   std_logic_vector(3 downto 0);
    arprot   : out   std_logic_vector(2 downto 0);
    arqos    : out   std_logic_vector(3 downto 0);
    arregion : out   std_logic_vector(3 downto 0);
    arvalid  : out   std_logic;
    arready  : in    std_logic;
    rid      : in    std_logic_vector(ID_WIDTH - 1 downto 0);
    rdata    : in    std_logic_vector(DATA_WIDTH - 1 downto 0);
    rresp    : in    std_logic_vector(1 downto 0);
    rlast    : in    std_logic;
    rvalid   : in    std_logic;
    rready   : out   std_logic
  );
end entity peripheral_bfm_master_axi4;

-- Tie the bus outputs to fixed levels without issuing transactions.

architecture rtl of peripheral_bfm_master_axi4 is

begin

  awid     <= (others => '0');
  awaddr   <= (others => '0');
  awlen    <= (others => '0');
  awsize   <= (others => '0');
  awburst  <= (others => '0');
  awlock   <= '0';
  awcache  <= (others => '0');
  awprot   <= (others => '0');
  awqos    <= (others => '0');
  awregion <= (others => '0');
  awvalid  <= '0';
  wdata    <= (others => '0');
  wstrb    <= (others => '0');
  wlast    <= '0';
  wvalid   <= '0';
  bready   <= '0';
  arid     <= (others => '0');
  araddr   <= (others => '0');
  arlen    <= (others => '0');
  arsize   <= (others => '0');
  arburst  <= (others => '0');
  arlock   <= '0';
  arcache  <= (others => '0');
  arprot   <= (others => '0');
  arqos    <= (others => '0');
  arregion <= (others => '0');
  arvalid  <= '0';
  rready   <= '0';

end architecture rtl;
