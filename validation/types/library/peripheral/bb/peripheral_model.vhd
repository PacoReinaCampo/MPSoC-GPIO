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
--              Types PERIPHERAL GPIO Reference Model         --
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

  -- One directed transaction and its expected response.

  type bus_tx_t is record
    -- Transfer parameters and expected result.
    is_write : boolean;
    addr     : std_logic_vector(13 downto 0);
    we       : std_logic_vector(1 downto 0);
    wdata    : std_logic_vector(15 downto 0);
    exp_data : std_logic_vector(15 downto 0);
  end record;

  -- Sequence of directed bus transactions.

  type bus_cases_t is array (natural range <>) of bus_tx_t;

  -- P1OUT=0x21 (word 0x10 hi), P1DIR=0x22 (word 0x11 lo), P1SEL=0x26 (word 0x13 lo)
  -- Transfer 0: Write P1OUT = 0xA5
  -- Transfer 1: Write P1DIR = 0xFF
  -- Transfer 2: Write P1SEL = 0x3C
  -- Transfer 3: Read P1OUT (hi byte)
  -- Transfer 4: Read P1DIR (lo byte)
  -- Transfer 5: Read P1SEL (lo byte)
  constant BUS_TEST_VECTOR : bus_cases_t(0 to 5) := ((true,  "00000000010000", "10", x"A500", x"0000"), (true,  "00000000010001", "01", x"00FF", x"0000"), (true,  "00000000010011", "01", x"003C", x"0000"), (false, "00000000010000", "00", x"0000", x"A500"), (false, "00000000010001", "00", x"0000", x"00FF"), (false, "00000000010011", "00", x"0000", x"003C"));

end package peripheral_types_model_pkg;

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
