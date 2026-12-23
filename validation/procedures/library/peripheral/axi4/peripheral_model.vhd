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
  use work.peripheral_axi4_pkg.all;

-- Publish the AXI4 GPIO controller reference interface.
package peripheral_types_model_pkg is

  component peripheral_types_model is
    port (
      -- AXI4 clock, active-low reset and bus signals.
      aclk     : in    std_logic;
      aresetn  : in    std_logic;
      awid     : in    std_logic_vector(3 downto 0);
      awaddr   : in    std_logic_vector(31 downto 0);
      awlen    : in    std_logic_vector(7 downto 0);
      awsize   : in    std_logic_vector(2 downto 0);
      awburst  : in    std_logic_vector(1 downto 0);
      awlock   : in    std_logic;
      awcache  : in    std_logic_vector(3 downto 0);
      awprot   : in    std_logic_vector(2 downto 0);
      awqos    : in    std_logic_vector(3 downto 0);
      awregion : in    std_logic_vector(3 downto 0);
      awvalid  : in    std_logic;
      awready  : out   std_logic;
      wdata    : in    std_logic_vector(31 downto 0);
      wstrb    : in    std_logic_vector(3 downto 0);
      wlast    : in    std_logic;
      wvalid   : in    std_logic;
      wready   : out   std_logic;
      bid      : out   std_logic_vector(3 downto 0);
      bresp    : out   std_logic_vector(1 downto 0);
      bvalid   : out   std_logic;
      bready   : in    std_logic;
      arid     : in    std_logic_vector(3 downto 0);
      araddr   : in    std_logic_vector(31 downto 0);
      arlen    : in    std_logic_vector(7 downto 0);
      arsize   : in    std_logic_vector(2 downto 0);
      arburst  : in    std_logic_vector(1 downto 0);
      arlock   : in    std_logic;
      arcache  : in    std_logic_vector(3 downto 0);
      arprot   : in    std_logic_vector(2 downto 0);
      arqos    : in    std_logic_vector(3 downto 0);
      arregion : in    std_logic_vector(3 downto 0);
      arvalid  : in    std_logic;
      arready  : out   std_logic;
      rid      : out   std_logic_vector(3 downto 0);
      rdata    : out   std_logic_vector(31 downto 0);
      rresp    : out   std_logic_vector(1 downto 0);
      rlast    : out   std_logic;
      rvalid   : out   std_logic;
      rready   : in    std_logic;
      irq_o    : out   std_logic;
      gpio_i   : in    std_logic_vector(31 downto 0);
      gpio_o   : out   std_logic_vector(31 downto 0);
      gpio_oe  : out   std_logic_vector(31 downto 0)
    );
  end component peripheral_types_model;

  -- Compare the AXI4 results against the expected values.

  procedure check_gpio_word (
    -- Diagnostic context and values to compare.
    constant LABEL_S : in string;
    constant DUT_VAL : in std_logic_vector(31 downto 0);
    constant REF_VAL : in std_logic_vector(31 downto 0);
    constant EXP_VAL : in std_logic_vector(31 downto 0)
  );

end package peripheral_types_model_pkg;

-- Implement the shared AXI4 verification helpers.

package body peripheral_types_model_pkg is

  -- Compare the AXI4 results against the expected values.

  procedure check_gpio_word (
    -- Diagnostic context and values to compare.
    constant LABEL_S : in string;
    constant DUT_VAL : in std_logic_vector(31 downto 0);
    constant REF_VAL : in std_logic_vector(31 downto 0);
    constant EXP_VAL : in std_logic_vector(31 downto 0)
  ) is
  begin

    -- Check the AXI4 VAL result against the expected response.
    a_dut_val : assert DUT_VAL = EXP_VAL and REF_VAL = EXP_VAL
      report "AXI4 GPIO mismatch in " & LABEL_S &
             " dut=" & to_hstring(DUT_VAL) & " exp=" & to_hstring(EXP_VAL)
      severity failure;

  end procedure check_gpio_word;

end package body peripheral_types_model_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_axi4_pkg.all;

-- Provide reference outputs for the AXI4 GPIO controller checks.

entity peripheral_types_model is
  port (
    -- AXI4 clock, active-low reset and bus signals.
    aclk     : in    std_logic;
    aresetn  : in    std_logic;
    awid     : in    std_logic_vector(3 downto 0);
    awaddr   : in    std_logic_vector(31 downto 0);
    awlen    : in    std_logic_vector(7 downto 0);
    awsize   : in    std_logic_vector(2 downto 0);
    awburst  : in    std_logic_vector(1 downto 0);
    awlock   : in    std_logic;
    awcache  : in    std_logic_vector(3 downto 0);
    awprot   : in    std_logic_vector(2 downto 0);
    awqos    : in    std_logic_vector(3 downto 0);
    awregion : in    std_logic_vector(3 downto 0);
    awvalid  : in    std_logic;
    awready  : out   std_logic;
    wdata    : in    std_logic_vector(31 downto 0);
    wstrb    : in    std_logic_vector(3 downto 0);
    wlast    : in    std_logic;
    wvalid   : in    std_logic;
    wready   : out   std_logic;
    bid      : out   std_logic_vector(3 downto 0);
    bresp    : out   std_logic_vector(1 downto 0);
    bvalid   : out   std_logic;
    bready   : in    std_logic;
    arid     : in    std_logic_vector(3 downto 0);
    araddr   : in    std_logic_vector(31 downto 0);
    arlen    : in    std_logic_vector(7 downto 0);
    arsize   : in    std_logic_vector(2 downto 0);
    arburst  : in    std_logic_vector(1 downto 0);
    arlock   : in    std_logic;
    arcache  : in    std_logic_vector(3 downto 0);
    arprot   : in    std_logic_vector(2 downto 0);
    arqos    : in    std_logic_vector(3 downto 0);
    arregion : in    std_logic_vector(3 downto 0);
    arvalid  : in    std_logic;
    arready  : out   std_logic;
    rid      : out   std_logic_vector(3 downto 0);
    rdata    : out   std_logic_vector(31 downto 0);
    rresp    : out   std_logic_vector(1 downto 0);
    rlast    : out   std_logic;
    rvalid   : out   std_logic;
    rready   : in    std_logic;
    irq_o    : out   std_logic;
    gpio_i   : in    std_logic_vector(31 downto 0);
    gpio_o   : out   std_logic_vector(31 downto 0);
    gpio_oe  : out   std_logic_vector(31 downto 0)
  );
end entity peripheral_types_model;

-- Reuse the GPIO core as the reference with matching bus widths.

architecture rtl of peripheral_types_model is

begin

  -- Use a second GPIO core to generate the reference response.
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
