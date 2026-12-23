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
  use work.peripheral_bb_pkg.all;

-- Publish the BackBone GPIO controller reference interface.
package peripheral_types_model_pkg is

  component peripheral_types_model is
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
  end component peripheral_types_model;

  -- Compare the BackBone results against the expected values.

  procedure check_gpio_word (
    -- Diagnostic context and values to compare.
    constant LABEL_S : in string;
    constant DUT_VAL : in std_logic_vector(15 downto 0);
    constant REF_VAL : in std_logic_vector(15 downto 0);
    constant EXP_VAL : in std_logic_vector(15 downto 0)
  );

end package peripheral_types_model_pkg;

-- Implement the shared BackBone verification helpers.

package body peripheral_types_model_pkg is

  -- Compare the BackBone results against the expected values.

  procedure check_gpio_word (
    -- Diagnostic context and values to compare.
    constant LABEL_S : in string;
    constant DUT_VAL : in std_logic_vector(15 downto 0);
    constant REF_VAL : in std_logic_vector(15 downto 0);
    constant EXP_VAL : in std_logic_vector(15 downto 0)
  ) is
  begin

    -- Check the BackBone VAL result against the expected response.
    a_dut_val : assert DUT_VAL = EXP_VAL and REF_VAL = EXP_VAL
      report "BB GPIO mismatch in " & LABEL_S &
             " dut=" & to_hstring(DUT_VAL) & " exp=" & to_hstring(EXP_VAL)
      severity failure;

  end procedure check_gpio_word;

end package body peripheral_types_model_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_bb_pkg.all;

-- Provide reference outputs for the BackBone GPIO controller checks.

entity peripheral_types_model is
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
end entity peripheral_types_model;

-- Reuse the GPIO core as the reference with matching bus widths.

architecture rtl of peripheral_types_model is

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
