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

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_wb_pkg.all;

-- Publish the Wishbone GPIO controller reference interface.
package peripheral_osvvm_model_pkg is

  component peripheral_osvvm_model is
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
  end component peripheral_osvvm_model;

  -- Coverage indices for register and pin activity.
  constant COV_BIN_REG_WRITE  : natural := 0;
  constant COV_BIN_PART_WRITE : natural := 1;
  constant COV_BIN_GPIO_IO    : natural := 2;
  constant COV_BIN_CORNER     : natural := 3;

  -- Four coverage bins for the directed test.

  subtype bus_cov_bins_t is CovBinType(0 to 3);

  -- Create the coverage bins with zero initial hits.

  function init_bus_cov return bus_cov_bins_t;
  -- Record one hit for the selected coverage bin.

  procedure mark_bus_bin (
    -- Coverage bins updated by the stimulus.
    variable bins : inout bus_cov_bins_t;
    -- Index of the coverage bin to increment.
    constant IDX : in natural
  );
  -- Check each bin against its required hit count.

  function all_bus_bins_covered (
    -- Coverage counters to inspect.
    bins : bus_cov_bins_t
  ) return boolean;

end package peripheral_osvvm_model_pkg;

-- Implement the shared Wishbone verification helpers.

package body peripheral_osvvm_model_pkg is

  -- Create the coverage bins with zero initial hits.

  function init_bus_cov return bus_cov_bins_t is

    -- Working result for the selected operation.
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

  end function init_bus_cov;

  -- Record one hit for the selected coverage bin.

  procedure mark_bus_bin (
    -- Coverage bins updated by the stimulus.
    variable bins : inout bus_cov_bins_t;
    -- Index of the coverage bin to increment.
    constant IDX : in natural
  ) is
  begin

    bins(IDX).Count := bins(IDX).Count + 1;

  end procedure mark_bus_bin;

  -- Check each bin against its required hit count.

  function all_bus_bins_covered (
    -- Coverage counters to inspect.
    bins : bus_cov_bins_t
  ) return boolean is
  begin

    for i in bins'range loop

      if bins(i).Count < bins(i).AtLeast then
        return false;
      end if;

    end loop;

    return true;

  end function all_bus_bins_covered;

end package body peripheral_osvvm_model_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_wb_pkg.all;

-- Provide reference outputs for the Wishbone GPIO controller checks.

entity peripheral_osvvm_model is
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
end entity peripheral_osvvm_model;

-- Reuse the GPIO core as the reference with matching bus widths.

architecture rtl of peripheral_osvvm_model is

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
