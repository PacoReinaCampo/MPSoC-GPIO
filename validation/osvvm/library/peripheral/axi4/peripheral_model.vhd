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
--              Osvvm PERIPHERAL GPIO Reference Model         --
--              AMBA4 AXI4 Bus Interface                      --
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
library osvvm;
use osvvm.CoveragePkg.all;
use work.peripheral_axi4_pkg.all;

package peripheral_osvvm_model_pkg is

  component peripheral_osvvm_model is
    port (
    aclk     : in  std_logic;
    aresetn  : in  std_logic;
    awid     : in  std_logic_vector(3 downto 0);
    awaddr   : in  std_logic_vector(31 downto 0);
    awlen    : in  std_logic_vector(7 downto 0);
    awsize   : in  std_logic_vector(2 downto 0);
    awburst  : in  std_logic_vector(1 downto 0);
    awlock   : in  std_logic;
    awcache  : in  std_logic_vector(3 downto 0);
    awprot   : in  std_logic_vector(2 downto 0);
    awqos    : in  std_logic_vector(3 downto 0);
    awregion : in  std_logic_vector(3 downto 0);
    awvalid  : in  std_logic;
    awready  : out std_logic;
    wdata    : in  std_logic_vector(31 downto 0);
    wstrb    : in  std_logic_vector(3 downto 0);
    wlast    : in  std_logic;
    wvalid   : in  std_logic;
    wready   : out std_logic;
    bid      : out std_logic_vector(3 downto 0);
    bresp    : out std_logic_vector(1 downto 0);
    bvalid   : out std_logic;
    bready   : in  std_logic;
    arid     : in  std_logic_vector(3 downto 0);
    araddr   : in  std_logic_vector(31 downto 0);
    arlen    : in  std_logic_vector(7 downto 0);
    arsize   : in  std_logic_vector(2 downto 0);
    arburst  : in  std_logic_vector(1 downto 0);
    arlock   : in  std_logic;
    arcache  : in  std_logic_vector(3 downto 0);
    arprot   : in  std_logic_vector(2 downto 0);
    arqos    : in  std_logic_vector(3 downto 0);
    arregion : in  std_logic_vector(3 downto 0);
    arvalid  : in  std_logic;
    arready  : out std_logic;
    rid      : out std_logic_vector(3 downto 0);
    rdata    : out std_logic_vector(31 downto 0);
    rresp    : out std_logic_vector(1 downto 0);
    rlast    : out std_logic;
    rvalid   : out std_logic;
    rready   : in  std_logic;
    irq_o    : out std_logic;
    gpio_i   : in  std_logic_vector(31 downto 0);
    gpio_o   : out std_logic_vector(31 downto 0);
    gpio_oe  : out std_logic_vector(31 downto 0)
    );
  end component peripheral_osvvm_model;

  constant COV_BIN_REG_WRITE : natural := 0;
  constant COV_BIN_PART_WRITE: natural := 1;
  constant COV_BIN_GPIO_IO   : natural := 2;
  constant COV_BIN_CORNER    : natural := 3;

  subtype bus_cov_bins_t is CovBinType(0 to 3);

  function init_bus_cov return bus_cov_bins_t;
  procedure mark_bus_bin(
    variable bins : inout bus_cov_bins_t;
    constant idx  : in natural
  );
  function all_bus_bins_covered(bins : bus_cov_bins_t) return boolean;

end package peripheral_osvvm_model_pkg;

package body peripheral_osvvm_model_pkg is
  function init_bus_cov return bus_cov_bins_t is
    variable res : bus_cov_bins_t;
  begin
    for i in res'range loop
      res(i) := (
        BinVal  => (1 => (i, i)),
        Action  => COV_COUNT,
        Count   => 0,
        AtLeast => 1,
        Weight  => 1
      );
    end loop;
    return res;
  end function;

  procedure mark_bus_bin(
    variable bins : inout bus_cov_bins_t;
    constant idx  : in natural
  ) is
  begin
    bins(idx).Count := bins(idx).Count + 1;
  end procedure;

  function all_bus_bins_covered(bins : bus_cov_bins_t) return boolean is
  begin
    for i in bins'range loop
      if bins(i).Count < bins(i).AtLeast then
        return false;
      end if;
    end loop;
    return true;
  end function;
end package body peripheral_osvvm_model_pkg;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.peripheral_axi4_pkg.all;

entity peripheral_osvvm_model is
  port (
    aclk     : in  std_logic;
    aresetn  : in  std_logic;
    awid     : in  std_logic_vector(3 downto 0);
    awaddr   : in  std_logic_vector(31 downto 0);
    awlen    : in  std_logic_vector(7 downto 0);
    awsize   : in  std_logic_vector(2 downto 0);
    awburst  : in  std_logic_vector(1 downto 0);
    awlock   : in  std_logic;
    awcache  : in  std_logic_vector(3 downto 0);
    awprot   : in  std_logic_vector(2 downto 0);
    awqos    : in  std_logic_vector(3 downto 0);
    awregion : in  std_logic_vector(3 downto 0);
    awvalid  : in  std_logic;
    awready  : out std_logic;
    wdata    : in  std_logic_vector(31 downto 0);
    wstrb    : in  std_logic_vector(3 downto 0);
    wlast    : in  std_logic;
    wvalid   : in  std_logic;
    wready   : out std_logic;
    bid      : out std_logic_vector(3 downto 0);
    bresp    : out std_logic_vector(1 downto 0);
    bvalid   : out std_logic;
    bready   : in  std_logic;
    arid     : in  std_logic_vector(3 downto 0);
    araddr   : in  std_logic_vector(31 downto 0);
    arlen    : in  std_logic_vector(7 downto 0);
    arsize   : in  std_logic_vector(2 downto 0);
    arburst  : in  std_logic_vector(1 downto 0);
    arlock   : in  std_logic;
    arcache  : in  std_logic_vector(3 downto 0);
    arprot   : in  std_logic_vector(2 downto 0);
    arqos    : in  std_logic_vector(3 downto 0);
    arregion : in  std_logic_vector(3 downto 0);
    arvalid  : in  std_logic;
    arready  : out std_logic;
    rid      : out std_logic_vector(3 downto 0);
    rdata    : out std_logic_vector(31 downto 0);
    rresp    : out std_logic_vector(1 downto 0);
    rlast    : out std_logic;
    rvalid   : out std_logic;
    rready   : in  std_logic;
    irq_o    : out std_logic;
    gpio_i   : in  std_logic_vector(31 downto 0);
    gpio_o   : out std_logic_vector(31 downto 0);
    gpio_oe  : out std_logic_vector(31 downto 0)
  );
end entity peripheral_osvvm_model;

architecture rtl of peripheral_osvvm_model is
  -- Reference behavioural model mirroring peripheral_gpio_axi4
begin
  u_ref : entity work.peripheral_gpio_axi4
    generic map (
      ID_WIDTH   => 4,
      ADDR_WIDTH => 32,
      DATA_WIDTH => 32,
      STRB_WIDTH => 4
    )
    port map (
      aclk     => aclk,
      aresetn  => aresetn,
      awid     => awid,
      awaddr   => awaddr,
      awlen    => awlen,
      awsize   => awsize,
      awburst  => awburst,
      awlock   => awlock,
      awcache  => awcache,
      awprot   => awprot,
      awqos    => awqos,
      awregion => awregion,
      awvalid  => awvalid,
      awready  => awready,
      wdata    => wdata,
      wstrb    => wstrb,
      wlast    => wlast,
      wvalid   => wvalid,
      wready   => wready,
      bid      => bid,
      bresp    => bresp,
      bvalid   => bvalid,
      bready   => bready,
      arid     => arid,
      araddr   => araddr,
      arlen    => arlen,
      arsize   => arsize,
      arburst  => arburst,
      arlock   => arlock,
      arcache  => arcache,
      arprot   => arprot,
      arqos    => arqos,
      arregion => arregion,
      arvalid  => arvalid,
      arready  => arready,
      rid      => rid,
      rdata    => rdata,
      rresp    => rresp,
      rlast    => rlast,
      rvalid   => rvalid,
      rready   => rready,
      irq_o    => irq_o,
      gpio_i   => gpio_i,
      gpio_o   => gpio_o,
      gpio_oe  => gpio_oe
    );
end architecture rtl;
