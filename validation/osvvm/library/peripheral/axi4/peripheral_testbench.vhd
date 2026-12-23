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
  use std.env.all;

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_axi4_pkg.all;
  use work.peripheral_osvvm_design_pkg.all;
  use work.peripheral_osvvm_model_pkg.all;

-- Compare the AXI4 GPIO controller with its reference on the same stimulus.

entity peripheral_osvvm_tb is
end entity peripheral_osvvm_tb;

-- Drive common inputs and check both sets of responses.

architecture test of peripheral_osvvm_tb is

  -- Common AXI4 stimulus for both instances.
  signal aclk     : std_logic                     := '0';
  signal aresetn  : std_logic                     := '0';
  signal awid     : std_logic_vector(3 downto 0)  := (others => '0');
  signal awaddr   : std_logic_vector(31 downto 0) := (others => '0');
  signal awlen    : std_logic_vector(7 downto 0)  := (others => '0');
  signal awsize   : std_logic_vector(2 downto 0)  := AXI_BURST_SIZE_WORD;
  signal awburst  : std_logic_vector(1 downto 0)  := AXI_BURST_TYPE_INCR;
  signal awlock   : std_logic                     := '0';
  signal awcache  : std_logic_vector(3 downto 0)  := (others => '0');
  signal awprot   : std_logic_vector(2 downto 0)  := AXI_PROTECTION_NORMAL;
  signal awqos    : std_logic_vector(3 downto 0)  := (others => '0');
  signal awregion : std_logic_vector(3 downto 0)  := (others => '0');
  signal awvalid  : std_logic                     := '0';
  signal wdata    : std_logic_vector(31 downto 0) := (others => '0');
  signal wstrb    : std_logic_vector(3 downto 0)  := (others => '0');
  signal wlast    : std_logic                     := '0';
  signal wvalid   : std_logic                     := '0';
  signal bready   : std_logic                     := '0';
  signal arid     : std_logic_vector(3 downto 0)  := (others => '0');
  signal araddr   : std_logic_vector(31 downto 0) := (others => '0');
  signal arlen    : std_logic_vector(7 downto 0)  := (others => '0');
  signal arsize   : std_logic_vector(2 downto 0)  := AXI_BURST_SIZE_WORD;
  signal arburst  : std_logic_vector(1 downto 0)  := AXI_BURST_TYPE_INCR;
  signal arlock   : std_logic                     := '0';
  signal arcache  : std_logic_vector(3 downto 0)  := (others => '0');
  signal arprot   : std_logic_vector(2 downto 0)  := AXI_PROTECTION_NORMAL;
  signal arqos    : std_logic_vector(3 downto 0)  := (others => '0');
  signal arregion : std_logic_vector(3 downto 0)  := (others => '0');
  signal arvalid  : std_logic                     := '0';
  signal rready   : std_logic                     := '0';
  signal gpio_i   : std_logic_vector(31 downto 0) := (others => '0');

  -- Paired design and reference outputs for comparison.
  signal awready_dut : std_logic;
  signal awready_ref : std_logic;
  signal wready_dut  : std_logic;
  signal wready_ref  : std_logic;
  signal bid_dut     : std_logic_vector(3 downto 0);
  signal bid_ref     : std_logic_vector(3 downto 0);
  signal bresp_dut   : std_logic_vector(1 downto 0);
  signal bresp_ref   : std_logic_vector(1 downto 0);
  signal bvalid_dut  : std_logic;
  signal bvalid_ref  : std_logic;
  signal arready_dut : std_logic;
  signal arready_ref : std_logic;
  signal rid_dut     : std_logic_vector(3 downto 0);
  signal rid_ref     : std_logic_vector(3 downto 0);
  signal rdata_dut   : std_logic_vector(31 downto 0);
  signal rdata_ref   : std_logic_vector(31 downto 0);
  signal rresp_dut   : std_logic_vector(1 downto 0);
  signal rresp_ref   : std_logic_vector(1 downto 0);
  signal rlast_dut   : std_logic;
  signal rlast_ref   : std_logic;
  signal rvalid_dut  : std_logic;
  signal rvalid_ref  : std_logic;
  signal irq_dut     : std_logic;
  signal irq_ref     : std_logic;
  signal gpio_o_dut  : std_logic_vector(31 downto 0);
  signal gpio_o_ref  : std_logic_vector(31 downto 0);
  signal gpio_oe_dut : std_logic_vector(31 downto 0);
  signal gpio_oe_ref : std_logic_vector(31 downto 0);

begin

  aclk <= not aclk after 5 ns;

  -- Connect the design under test to the bus signals.
  u_dut : entity work.peripheral_osvvm_design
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
      awready  => awready_dut,
      wdata    => wdata,
      wstrb    => wstrb,
      wlast    => wlast,
      wvalid   => wvalid,
      wready   => wready_dut,
      bid      => bid_dut,
      bresp    => bresp_dut,
      bvalid   => bvalid_dut,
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
      arready  => arready_dut,
      rid      => rid_dut,
      rdata    => rdata_dut,
      rresp    => rresp_dut,
      rlast    => rlast_dut,
      rvalid   => rvalid_dut,
      rready   => rready,
      irq_o    => irq_dut,
      gpio_i   => gpio_i,
      gpio_o   => gpio_o_dut,
      gpio_oe  => gpio_oe_dut
    );

  -- Drive the reference with the same inputs as the design under test.
  u_model : entity work.peripheral_osvvm_model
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
      awready  => awready_ref,
      wdata    => wdata,
      wstrb    => wstrb,
      wlast    => wlast,
      wvalid   => wvalid,
      wready   => wready_ref,
      bid      => bid_ref,
      bresp    => bresp_ref,
      bvalid   => bvalid_ref,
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
      arready  => arready_ref,
      rid      => rid_ref,
      rdata    => rdata_ref,
      rresp    => rresp_ref,
      rlast    => rlast_ref,
      rvalid   => rvalid_ref,
      rready   => rready,
      irq_o    => irq_ref,
      gpio_i   => gpio_i,
      gpio_o   => gpio_o_ref,
      gpio_oe  => gpio_oe_ref
    );

  -- Reset both instances and exercise the AXI4 interface.
  p_stimulus : process

    -- Coverage counters for this test sequence.
    variable cov : bus_cov_bins_t := init_bus_cov;
    -- Hold the bus in reset before the first transfer.

    procedure reset_bus is
    begin

      aresetn <= '0';
      awvalid <= '0';
      wvalid  <= '0';
      bready  <= '0';
      arvalid <= '0';
      rready  <= '0';
      gpio_i  <= (others => '0');
      wait until falling_edge(aclk);
      wait until falling_edge(aclk);
      aresetn <= '1';
      wait until falling_edge(aclk);

    end procedure reset_bus;

    -- Perform one AXI4 write transfer.

    procedure axi_write (
      -- Transfer address and transaction parameters.
      constant ADDR     : in std_logic_vector(31 downto 0);
      constant STRB     : in std_logic_vector(3 downto 0);
      constant DATA     : in std_logic_vector(31 downto 0);
      constant EXP_RESP : in std_logic_vector(1 downto 0)
    ) is
    begin

      wait until falling_edge(aclk);
      awid    <= x"1";
      awaddr  <= ADDR;
      awlen   <= x"00";
      awvalid <= '1';
      wait until rising_edge(aclk);

      while awready_dut /= '1' loop wait until rising_edge(aclk); end loop;

      wait until falling_edge(aclk);
      awvalid <= '0';
      wdata   <= DATA;
      wstrb   <= STRB;
      wlast   <= '1';
      wvalid  <= '1';
      wait until rising_edge(aclk);

      while wready_dut /= '1' loop wait until rising_edge(aclk); end loop;

      wait until falling_edge(aclk);
      wvalid <= '0';
      wlast  <= '0';
      bready <= '1';
      wait until rising_edge(aclk);

      while bvalid_dut /= '1' loop wait until rising_edge(aclk); end loop;

      -- Check the AXI4 BRESP result against the expected response.
      a_bresp : assert bresp_dut = EXP_RESP and bresp_ref = EXP_RESP
        report "AXI4 bresp mismatch" severity failure;
      wait until falling_edge(aclk);
      bready <= '0';

    end procedure axi_write;

    -- Perform one AXI4 read and check the returned data.

    procedure axi_read (
      -- Transfer address and transaction parameters.
      constant ADDR     : in std_logic_vector(31 downto 0);
      constant EXP_DATA : in std_logic_vector(31 downto 0);
      constant EXP_RESP : in std_logic_vector(1 downto 0)
    ) is
    begin

      wait until falling_edge(aclk);
      arid    <= x"2";
      araddr  <= ADDR;
      arlen   <= x"00";
      arvalid <= '1';
      wait until rising_edge(aclk);

      while arready_dut /= '1' loop wait until rising_edge(aclk); end loop;

      wait until falling_edge(aclk);
      arvalid <= '0';
      rready  <= '1';
      wait until rising_edge(aclk);

      while rvalid_dut /= '1' loop wait until rising_edge(aclk); end loop;

      -- Check the AXI4 RRESP result against the expected response.
      a_rresp : assert rresp_dut = EXP_RESP and rresp_ref = EXP_RESP
        report "AXI4 rresp mismatch" severity failure;

      if EXP_RESP = AXI_RESPONSE_OKAY then
        -- Check the AXI4 RDATA result against the expected response.
        a_rdata : assert rdata_dut = EXP_DATA and rdata_ref = EXP_DATA
          report "AXI4 read data mismatch" severity failure;
      end if;

      wait until falling_edge(aclk);
      rready <= '0';

    end procedure axi_read;

  begin

    reset_bus;
    axi_write(x"00000004",
              "1111",
              x"0000FFFF",
              AXI_RESPONSE_OKAY);
    axi_write(x"00000008",
              "1111",
              x"12345678",
              AXI_RESPONSE_OKAY);
    mark_bus_bin(cov,
                 COV_BIN_REG_WRITE);
    axi_write(x"00000008",
              "0101",
              x"00AA00BB",
              AXI_RESPONSE_OKAY);
    mark_bus_bin(cov,
                 COV_BIN_PART_WRITE);
    axi_read (x"00000008",
              x"12AA56BB",
              AXI_RESPONSE_OKAY);
    gpio_i <= x"A5A55A5A";

    for k in 0 to 4 loop wait until rising_edge(aclk); end loop;

    axi_read (x"0000000C",
              x"A5A55A5A",
              AXI_RESPONSE_OKAY);
    -- Compare both pin values and output enables.
    a_gpio_o : assert gpio_o_dut = gpio_o_ref and gpio_oe_dut = gpio_oe_ref
      report "AXI4 GPIO pin mismatch" severity failure;
    mark_bus_bin(cov,
                 COV_BIN_GPIO_IO);
    axi_read (x"00000400",
              x"00000000",
              AXI_RESPONSE_SLAVE_ERROR);
    mark_bus_bin(cov,
                 COV_BIN_CORNER);
    -- Every required coverage bin must have at least one hit.
    a_bus_coverage : assert all_bus_bins_covered(cov)
      report "OSVVM AXI4 GPIO coverage incomplete" severity failure;
    report "Peripheral osvvm AXI4 GPIO PASS" severity note;
    finish;
    wait;

  end process p_stimulus;

end architecture test;
