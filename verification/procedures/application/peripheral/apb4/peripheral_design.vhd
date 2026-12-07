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
--              Procedures PERIPHERAL GPIO Design Wrapper     --
--              AMBA4 APB-Lite Bus Interface                  --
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
use work.peripheral_apb4_pkg.all;

package peripheral_types_design_pkg is

  component peripheral_types_design is
    port (
    pclk    : in  std_logic;
    presetn : in  std_logic;
    psel    : in  std_logic;
    penable : in  std_logic;
    paddr   : in  std_logic_vector(PADDR_SIZE-1 downto 0);
    pwrite  : in  std_logic;
    pstrb   : in  std_logic_vector(PSTRB_SIZE-1 downto 0);
    pwdata  : in  std_logic_vector(PDATA_SIZE-1 downto 0);
    prdata  : out std_logic_vector(PDATA_SIZE-1 downto 0);
    pready  : out std_logic;
    pslverr : out std_logic;
    irq_o   : out std_logic;
    gpio_i  : in  std_logic_vector(PDATA_SIZE-1 downto 0);
    gpio_o  : out std_logic_vector(PDATA_SIZE-1 downto 0);
    gpio_oe : out std_logic_vector(PDATA_SIZE-1 downto 0)
    );
  end component peripheral_types_design;

end package peripheral_types_design_pkg;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.peripheral_apb4_pkg.all;

entity peripheral_types_design is
  port (
    pclk    : in  std_logic;
    presetn : in  std_logic;
    psel    : in  std_logic;
    penable : in  std_logic;
    paddr   : in  std_logic_vector(PADDR_SIZE-1 downto 0);
    pwrite  : in  std_logic;
    pstrb   : in  std_logic_vector(PSTRB_SIZE-1 downto 0);
    pwdata  : in  std_logic_vector(PDATA_SIZE-1 downto 0);
    prdata  : out std_logic_vector(PDATA_SIZE-1 downto 0);
    pready  : out std_logic;
    pslverr : out std_logic;
    irq_o   : out std_logic;
    gpio_i  : in  std_logic_vector(PDATA_SIZE-1 downto 0);
    gpio_o  : out std_logic_vector(PDATA_SIZE-1 downto 0);
    gpio_oe : out std_logic_vector(PDATA_SIZE-1 downto 0)
  );
end entity peripheral_types_design;

architecture rtl of peripheral_types_design is
begin
  u_dut : entity work.peripheral_gpio_apb4
    generic map (
      PDATA_SIZE => PDATA_SIZE,
      PADDR_SIZE => PADDR_SIZE
    )
    port map (
      PRESETn => presetn,
      PCLK    => pclk,
      PSEL    => psel,
      PENABLE => penable,
      PADDR   => paddr,
      PWRITE  => pwrite,
      PSTRB   => pstrb,
      PWDATA  => pwdata,
      PRDATA  => prdata,
      PREADY  => pready,
      PSLVERR => pslverr,
      irq_o   => irq_o,
      gpio_i  => gpio_i,
      gpio_o  => gpio_o,
      gpio_oe => gpio_oe
    );
end architecture rtl;
