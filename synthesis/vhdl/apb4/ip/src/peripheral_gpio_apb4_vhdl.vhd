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
--              Peripheral-GPIO for MPSoC                                     --
--              Network on Chip for MPSoC                                     --
--              APB4 Bus Interface                                            --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2018-2026 by the author(s)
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

entity peripheral_gpio_apb4_vhdl is
  port (
    -- Common and peripheral signals
    PRESETn                   : in  std_logic;
    PCLK                      : in  std_logic;
    irq_o                     : out std_logic;
    gpio_i                    : in  std_logic_vector(31 downto 0);
    gpio_o                    : out std_logic_vector(31 downto 0);
    gpio_oe                   : out std_logic_vector(31 downto 0);

    -- APB4 slave interface
    s_apb4_paddr              : in  std_logic_vector(31 downto 0);
    s_apb4_psel               : in  std_logic;
    s_apb4_penable            : in  std_logic;
    s_apb4_pwrite             : in  std_logic;
    s_apb4_pstrb              : in  std_logic_vector(3 downto 0);
    s_apb4_pwdata             : in  std_logic_vector(31 downto 0);
    s_apb4_prdata             : out std_logic_vector(31 downto 0);
    s_apb4_pready             : out std_logic;
    s_apb4_pslverr            : out std_logic
  );
end entity peripheral_gpio_apb4_vhdl;

architecture rtl of peripheral_gpio_apb4_vhdl is
begin

  u_peripheral : entity work.peripheral_gpio_apb4
    generic map (
      PADDR_SIZE => 32,
      PDATA_SIZE => 32
    )
    port map (
      PADDR                     => s_apb4_paddr,
      PRESETn                   => PRESETn,
      PCLK                      => PCLK,
      PSEL                      => s_apb4_psel,
      PENABLE                   => s_apb4_penable,
      PWRITE                    => s_apb4_pwrite,
      PSTRB                     => s_apb4_pstrb,
      PWDATA                    => s_apb4_pwdata,
      PRDATA                    => s_apb4_prdata,
      PREADY                    => s_apb4_pready,
      PSLVERR                   => s_apb4_pslverr,
      irq_o                     => irq_o,
      gpio_i                    => gpio_i,
      gpio_o                    => gpio_o,
      gpio_oe                   => gpio_oe
    );

end architecture rtl;
