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

-- Publish the APB4 GPIO controller reference interface.
package peripheral_types_model_pkg is

  component peripheral_types_model is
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
  end component peripheral_types_model;

  -- One directed transaction and its expected response.

  type bus_tx_t is record
    -- Transfer parameters and expected result.
    is_write : boolean;
    addr     : std_logic_vector(PADDR_SIZE - 1 downto 0);
    strb     : std_logic_vector(PSTRB_SIZE - 1 downto 0);
    wdata    : std_logic_vector(PDATA_SIZE - 1 downto 0);
    exp_data : std_logic_vector(PDATA_SIZE - 1 downto 0);
  end record;

  -- Sequence of directed bus transactions.

  type bus_cases_t is array (natural range <>) of bus_tx_t;

  -- Transfer 0: DIRECTION
  -- Transfer 1: OUTPUT
  -- Transfer 2: Read OUTPUT
  -- Transfer 3: Partial OUTPUT
  -- Transfer 4: Readback
  -- Transfer 5: Read DIRECTION
  constant BUS_TEST_VECTOR : bus_cases_t(0 to 5) := ((true,  x"00000001", "1111", x"0000FFFF", x"00000000"), (true,  x"00000002", "1111", x"12345678", x"00000000"), (false, x"00000002", "0000", x"00000000", x"12345678"), (true,  x"00000002", "0101", x"00AA00BB", x"00000000"), (false, x"00000002", "0000", x"00000000", x"12AA56BB"), (false, x"00000001", "0000", x"00000000", x"0000FFFF"));

end package peripheral_types_model_pkg;

library ieee;
  use ieee.std_logic_1164.all;
  use ieee.numeric_std.all;
  use work.peripheral_apb4_pkg.all;

-- Provide reference outputs for the APB4 GPIO controller checks.

entity peripheral_types_model is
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
end entity peripheral_types_model;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_types_model is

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
