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
--              BackBone Bus Interface                        --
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
  use work.peripheral_bb_pkg.all;

-- Publish the BackBone GPIO controller reference interface.
package peripheral_osvvm_model_pkg is

  component peripheral_osvvm_model is
    port (
      -- BackBone clock, reset and peripheral signals.
      mclk       : in    std_logic;
      puc_rst    : in    std_logic;
      per_addr   : in    std_logic_vector(13 downto 0);
      per_din    : in    std_logic_vector(15 downto 0);
      per_en     : in    std_logic;
      per_we     : in    std_logic_vector(1 downto 0);
      per_dout   : out   std_logic_vector(15 downto 0);
      p1_din     : in    std_logic_vector(7 downto 0);
      p2_din     : in    std_logic_vector(7 downto 0);
      p3_din     : in    std_logic_vector(7 downto 0);
      p4_din     : in    std_logic_vector(7 downto 0);
      p5_din     : in    std_logic_vector(7 downto 0);
      p6_din     : in    std_logic_vector(7 downto 0);
      p1_dout    : out   std_logic_vector(7 downto 0);
      p1_dout_en : out   std_logic_vector(7 downto 0);
      p1_sel     : out   std_logic_vector(7 downto 0);
      p2_dout    : out   std_logic_vector(7 downto 0);
      p2_dout_en : out   std_logic_vector(7 downto 0);
      p2_sel     : out   std_logic_vector(7 downto 0);
      p3_dout    : out   std_logic_vector(7 downto 0);
      p3_dout_en : out   std_logic_vector(7 downto 0);
      p3_sel     : out   std_logic_vector(7 downto 0);
      p4_dout    : out   std_logic_vector(7 downto 0);
      p4_dout_en : out   std_logic_vector(7 downto 0);
      p4_sel     : out   std_logic_vector(7 downto 0);
      p5_dout    : out   std_logic_vector(7 downto 0);
      p5_dout_en : out   std_logic_vector(7 downto 0);
      p5_sel     : out   std_logic_vector(7 downto 0);
      p6_dout    : out   std_logic_vector(7 downto 0);
      p6_dout_en : out   std_logic_vector(7 downto 0);
      p6_sel     : out   std_logic_vector(7 downto 0);
      p1dir      : out   std_logic_vector(7 downto 0);
      p1ifg      : out   std_logic_vector(7 downto 0);
      irq_port1  : out   std_logic;
      irq_port2  : out   std_logic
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

-- Implement the shared BackBone verification helpers.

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
  use work.peripheral_bb_pkg.all;

-- Provide reference outputs for the BackBone GPIO controller checks.

entity peripheral_osvvm_model is
  port (
    -- BackBone clock, reset and peripheral signals.
    mclk       : in    std_logic;
    puc_rst    : in    std_logic;
    per_addr   : in    std_logic_vector(13 downto 0);
    per_din    : in    std_logic_vector(15 downto 0);
    per_en     : in    std_logic;
    per_we     : in    std_logic_vector(1 downto 0);
    per_dout   : out   std_logic_vector(15 downto 0);
    p1_din     : in    std_logic_vector(7 downto 0);
    p2_din     : in    std_logic_vector(7 downto 0);
    p3_din     : in    std_logic_vector(7 downto 0);
    p4_din     : in    std_logic_vector(7 downto 0);
    p5_din     : in    std_logic_vector(7 downto 0);
    p6_din     : in    std_logic_vector(7 downto 0);
    p1_dout    : out   std_logic_vector(7 downto 0);
    p1_dout_en : out   std_logic_vector(7 downto 0);
    p1_sel     : out   std_logic_vector(7 downto 0);
    p2_dout    : out   std_logic_vector(7 downto 0);
    p2_dout_en : out   std_logic_vector(7 downto 0);
    p2_sel     : out   std_logic_vector(7 downto 0);
    p3_dout    : out   std_logic_vector(7 downto 0);
    p3_dout_en : out   std_logic_vector(7 downto 0);
    p3_sel     : out   std_logic_vector(7 downto 0);
    p4_dout    : out   std_logic_vector(7 downto 0);
    p4_dout_en : out   std_logic_vector(7 downto 0);
    p4_sel     : out   std_logic_vector(7 downto 0);
    p5_dout    : out   std_logic_vector(7 downto 0);
    p5_dout_en : out   std_logic_vector(7 downto 0);
    p5_sel     : out   std_logic_vector(7 downto 0);
    p6_dout    : out   std_logic_vector(7 downto 0);
    p6_dout_en : out   std_logic_vector(7 downto 0);
    p6_sel     : out   std_logic_vector(7 downto 0);
    p1dir      : out   std_logic_vector(7 downto 0);
    p1ifg      : out   std_logic_vector(7 downto 0);
    irq_port1  : out   std_logic;
    irq_port2  : out   std_logic
  );
end entity peripheral_osvvm_model;

-- Reuse the GPIO core as the reference with matching bus widths.

architecture rtl of peripheral_osvvm_model is

begin

  -- Use a second GPIO core to generate the reference response.
  u_ref : entity work.peripheral_gpio_bb
    port map (
      irq_port1  => irq_port1,
      irq_port2  => irq_port2,
      p1_dout    => p1_dout,
      p1_dout_en => p1_dout_en,
      p1_sel     => p1_sel,
      p2_dout    => p2_dout,
      p2_dout_en => p2_dout_en,
      p2_sel     => p2_sel,
      p3_dout    => p3_dout,
      p3_dout_en => p3_dout_en,
      p3_sel     => p3_sel,
      p4_dout    => p4_dout,
      p4_dout_en => p4_dout_en,
      p4_sel     => p4_sel,
      p5_dout    => p5_dout,
      p5_dout_en => p5_dout_en,
      p5_sel     => p5_sel,
      p6_dout    => p6_dout,
      p6_dout_en => p6_dout_en,
      p6_sel     => p6_sel,
      per_dout   => per_dout,
      p1dir      => p1dir,
      p1ifg      => p1ifg,
      mclk       => mclk,
      p1_din     => p1_din,
      p2_din     => p2_din,
      p3_din     => p3_din,
      p4_din     => p4_din,
      p5_din     => p5_din,
      p6_din     => p6_din,
      per_addr   => per_addr,
      per_din    => per_din,
      per_en     => per_en,
      per_we     => per_we,
      puc_rst    => puc_rst
    );

end architecture rtl;
