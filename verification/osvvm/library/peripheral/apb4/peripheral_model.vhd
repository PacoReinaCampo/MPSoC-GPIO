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

library osvvm;
  use osvvm.CoveragePkg.all;
  use work.peripheral_apb4_pkg.all;

-- Publish the APB4 GPIO controller reference interface.
package peripheral_osvvm_model_pkg is

  component peripheral_osvvm_model is
    port (
      -- APB4 clock, active-low reset and bus signals.
      pclk    : in    std_logic;
      presetn : in    std_logic;
      psel    : in    std_logic;
      penable : in    std_logic;
      paddr   : in    std_logic_vector(PADDR_SIZE - 1 downto 0);
      pwrite  : in    std_logic;
      pstrb   : in    std_logic_vector(PSTRB_SIZE - 1 downto 0);
      pwdata  : in    std_logic_vector(PDATA_SIZE - 1 downto 0);
      prdata  : out   std_logic_vector(PDATA_SIZE - 1 downto 0);
      pready  : out   std_logic;
      pslverr : out   std_logic;
      irq_o   : out   std_logic;
      gpio_i  : in    std_logic_vector(PDATA_SIZE - 1 downto 0);
      gpio_o  : out   std_logic_vector(PDATA_SIZE - 1 downto 0);
      gpio_oe : out   std_logic_vector(PDATA_SIZE - 1 downto 0)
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

-- Implement the shared APB4 verification helpers.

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
  use work.peripheral_apb4_pkg.all;

-- Provide reference outputs for the APB4 GPIO controller checks.

entity peripheral_osvvm_model is
  port (
    -- APB4 clock, active-low reset and bus signals.
    pclk    : in    std_logic;
    presetn : in    std_logic;
    psel    : in    std_logic;
    penable : in    std_logic;
    paddr   : in    std_logic_vector(PADDR_SIZE - 1 downto 0);
    pwrite  : in    std_logic;
    pstrb   : in    std_logic_vector(PSTRB_SIZE - 1 downto 0);
    pwdata  : in    std_logic_vector(PDATA_SIZE - 1 downto 0);
    prdata  : out   std_logic_vector(PDATA_SIZE - 1 downto 0);
    pready  : out   std_logic;
    pslverr : out   std_logic;
    irq_o   : out   std_logic;
    gpio_i  : in    std_logic_vector(PDATA_SIZE - 1 downto 0);
    gpio_o  : out   std_logic_vector(PDATA_SIZE - 1 downto 0);
    gpio_oe : out   std_logic_vector(PDATA_SIZE - 1 downto 0)
  );
end entity peripheral_osvvm_model;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_osvvm_model is

  -- GPIO register words indexed by the decoded address.

  type reg_file_t is array (0 to 8) of std_logic_vector(PDATA_SIZE - 1 downto 0);

  -- GPIO register bank and input history.
  signal regs   : reg_file_t                                := (others => (others => '0'));
  signal sync0  : std_logic_vector(PDATA_SIZE - 1 downto 0) := (others => '0');
  signal sync1  : std_logic_vector(PDATA_SIZE - 1 downto 0) := (others => '0');
  signal dly    : std_logic_vector(PDATA_SIZE - 1 downto 0) := (others => '0');
  signal r_edge : std_logic_vector(PDATA_SIZE - 1 downto 0) := (others => '0');
  signal f_edge : std_logic_vector(PDATA_SIZE - 1 downto 0) := (others => '0');

begin

  pready  <= '1';
  pslverr <= '0';

  -- Update register contents, pin outputs and interrupt status.
  p_gpio_registers : process (pclk, presetn)

    -- Register index and intermediate transfer values.
    variable idx_v : integer;
    variable tr_st : std_logic_vector(PDATA_SIZE - 1 downto 0);
    variable val_v : std_logic_vector(PDATA_SIZE - 1 downto 0);
    variable irq_v : std_logic;

  begin

    if presetn = '0' then
      regs    <= (others => (others => '0'));
      sync0   <= (others => '0');
      sync1   <= (others => '0');
      dly     <= (others => '0');
      r_edge  <= (others => '0');
      f_edge  <= (others => '0');
      prdata  <= (others => '0');
      gpio_o  <= (others => '0');
      gpio_oe <= (others => '0');
      irq_o   <= '0';
    elsif rising_edge(pclk) then

      for n in 0 to PDATA_SIZE - 1 loop

        if regs(4)(n) = '1' then
          tr_st(n) := (regs(5)(n) and f_edge(n)) or (regs(6)(n) and r_edge(n));
        else
          tr_st(n) := (regs(5)(n) and not regs(3)(n)) or (regs(6)(n) and regs(3)(n));
        end if;

      end loop;

      regs(7) <= regs(7) or tr_st;
      sync0   <= gpio_i;
      sync1   <= sync0;
      regs(3) <= sync1;
      dly     <= regs(3);
      r_edge  <= regs(3) and not dly;
      f_edge  <= dly and not regs(3);

      for n in 0 to PDATA_SIZE - 1 loop

        if regs(0)(n) = '1' then
          gpio_o(n)  <= '0';
          gpio_oe(n) <= regs(1)(n) and not regs(2)(n);
        else
          gpio_o(n)  <= regs(2)(n);
          gpio_oe(n) <= regs(1)(n);
        end if;

      end loop;

      irq_v := '0';

      for n in 0 to PDATA_SIZE - 1 loop

        irq_v := irq_v or (regs(8)(n) and regs(7)(n));

      end loop;

      irq_o <= irq_v;

      if psel = '1' and penable = '1' and pwrite = '1' then
        idx_v := to_integer(unsigned(paddr));
        if idx_v = 7 then
          val_v := regs(7);

          for b in 0 to PSTRB_SIZE - 1 loop

            if pstrb(b) = '1' then
              val_v(8 * b + 7 downto 8 * b) := regs(7)(8 * b + 7 downto 8 * b) and not pwdata(8 * b + 7 downto 8 * b);
            end if;

          end loop;

          regs(7) <= val_v or tr_st;
        elsif idx_v <= 8 then
          if idx_v = 3 then idx_v := 2; end if;
          val_v                   := regs(idx_v);

          for b in 0 to PSTRB_SIZE - 1 loop

            if pstrb(b) = '1' then
              val_v(8 * b + 7 downto 8 * b) := pwdata(8 * b + 7 downto 8 * b);
            end if;

          end loop;

          regs(idx_v) <= val_v;
        end if;
      end if;

      if psel = '1' and pwrite = '0' then
        idx_v := to_integer(unsigned(paddr));
        if idx_v <= 8 then
          prdata <= regs(idx_v);
        else
          prdata <= (others => '0');
        end if;
      end if;
    end if;

  end process p_gpio_registers;

end architecture rtl;
