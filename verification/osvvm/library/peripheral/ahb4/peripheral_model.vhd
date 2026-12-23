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
--              AMBA4 AHB-Lite Bus Interface                  --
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
  use work.peripheral_ahb4_pkg.all;

-- Publish the AHB4 GPIO controller reference interface.
package peripheral_osvvm_model_pkg is

  component peripheral_osvvm_model is
    port (
      -- AHB4 clock, active-low reset and bus signals.
      hclk      : in    std_logic;
      hresetn   : in    std_logic;
      hsel      : in    std_logic;
      haddr     : in    std_logic_vector(31 downto 0);
      hwdata    : in    std_logic_vector(31 downto 0);
      hwrite    : in    std_logic;
      hsize     : in    std_logic_vector(2 downto 0);
      hburst    : in    std_logic_vector(2 downto 0);
      hprot     : in    std_logic_vector(3 downto 0);
      htrans    : in    std_logic_vector(1 downto 0);
      hmastlock : in    std_logic;
      hready    : in    std_logic;
      hrdata    : out   std_logic_vector(31 downto 0);
      hreadyout : out   std_logic;
      hresp     : out   std_logic;
      irq_o     : out   std_logic;
      gpio_i    : in    std_logic_vector(31 downto 0);
      gpio_o    : out   std_logic_vector(31 downto 0);
      gpio_oe   : out   std_logic_vector(31 downto 0)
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

-- Implement the shared AHB4 verification helpers.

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
  use work.peripheral_ahb4_pkg.all;

-- Provide reference outputs for the AHB4 GPIO controller checks.

entity peripheral_osvvm_model is
  port (
    -- AHB4 clock, active-low reset and bus signals.
    hclk      : in    std_logic;
    hresetn   : in    std_logic;
    hsel      : in    std_logic;
    haddr     : in    std_logic_vector(31 downto 0);
    hwdata    : in    std_logic_vector(31 downto 0);
    hwrite    : in    std_logic;
    hsize     : in    std_logic_vector(2 downto 0);
    hburst    : in    std_logic_vector(2 downto 0);
    hprot     : in    std_logic_vector(3 downto 0);
    htrans    : in    std_logic_vector(1 downto 0);
    hmastlock : in    std_logic;
    hready    : in    std_logic;
    hrdata    : out   std_logic_vector(31 downto 0);
    hreadyout : out   std_logic;
    hresp     : out   std_logic;
    irq_o     : out   std_logic;
    gpio_i    : in    std_logic_vector(31 downto 0);
    gpio_o    : out   std_logic_vector(31 downto 0);
    gpio_oe   : out   std_logic_vector(31 downto 0)
  );
end entity peripheral_osvvm_model;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_osvvm_model is

  -- GPIO register words indexed by the decoded address.

  type reg_file_t is array (0 to 8) of std_logic_vector(31 downto 0);

  -- GPIO register bank and input history.
  signal regs   : reg_file_t                    := (others => (others => '0'));
  signal sync0  : std_logic_vector(31 downto 0) := (others => '0');
  signal sync1  : std_logic_vector(31 downto 0) := (others => '0');
  signal in_dly : std_logic_vector(31 downto 0) := (others => '0');
  signal r_edge : std_logic_vector(31 downto 0) := (others => '0');
  signal f_edge : std_logic_vector(31 downto 0) := (others => '0');
  signal act_q  : std_logic                     := '0';
  signal wr_q   : std_logic                     := '0';
  signal err_q  : std_logic                     := '0';
  signal adr_q  : std_logic_vector(31 downto 0) := (others => '0');
  signal sz_q   : std_logic_vector(2 downto 0)  := HSIZE_WORD;

begin

  -- Update register contents, pin outputs and interrupt status.
  p_gpio_registers : process (hclk, hresetn)

    -- Byte enables and decoded register selection.
    variable be_v    : std_logic_vector(3 downto 0);
    variable idx_q   : integer;
    variable idx_in  : integer;
    variable oob_v   : boolean;
    variable tr_st   : std_logic_vector(31 downto 0);
    variable nxt_val : std_logic_vector(31 downto 0);
    variable irq_v   : std_logic;

  begin

    if hresetn = '0' then
      regs      <= (others => (others => '0'));
      sync0     <= (others => '0');
      sync1     <= (others => '0');
      in_dly    <= (others => '0');
      r_edge    <= (others => '0');
      f_edge    <= (others => '0');
      act_q     <= '0';
      wr_q      <= '0';
      err_q     <= '0';
      adr_q     <= (others => '0');
      sz_q      <= HSIZE_WORD;
      hreadyout <= '1';
      hresp     <= HRESP_OKAY;
      hrdata    <= (others => '0');
      gpio_o    <= (others => '0');
      gpio_oe   <= (others => '0');
      irq_o     <= '0';
    elsif rising_edge(hclk) then

      for n in 0 to 31 loop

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
      in_dly  <= regs(3);
      r_edge  <= regs(3) and not in_dly;
      f_edge  <= in_dly and not regs(3);

      for n in 0 to 31 loop

        if regs(0)(n) = '1' then
          gpio_o(n)  <= '0';
          gpio_oe(n) <= regs(1)(n) and not regs(2)(n);
        else
          gpio_o(n)  <= regs(2)(n);
          gpio_oe(n) <= regs(1)(n);
        end if;

      end loop;

      irq_v := '0';

      for n in 0 to 31 loop

        irq_v := irq_v or (regs(8)(n) and regs(7)(n));

      end loop;

      irq_o <= irq_v;

      case sz_q is

        when HSIZE_BYTE =>

          case adr_q(1 downto 0) is

            when "00" => be_v := "0001";

            when "01" => be_v := "0010";

            when "10" => be_v := "0100";

            when others => be_v := "1000";

          end case;

        when HSIZE_HWORD =>

          if adr_q(1) = '1' then be_v := "1100"; else be_v := "0011"; end if;

        when others =>

          be_v := "1111";

      end case;

      if err_q = '1' then
        err_q     <= '0';
        hreadyout <= '1';
        hresp     <= HRESP_ERROR;
        act_q     <= '0';
      else
        idx_q   := to_integer(unsigned(adr_q(5 downto 2)));
        nxt_val := (others => '0');
        if act_q = '1' and wr_q = '1' and hready = '1' and idx_q <= 8 then
          if idx_q = 7 then
            nxt_val := regs(7);

            for b in 0 to 3 loop

              if be_v(b) = '1' then
                nxt_val(8 * b + 7 downto 8 * b) := regs(7)(8 * b + 7 downto 8 * b) and not hwdata(8 * b + 7 downto 8 * b);
              end if;

            end loop;

            nxt_val := nxt_val or tr_st;
            regs(7) <= nxt_val;
          else
            if idx_q = 3 then idx_q := 2; end if;
            nxt_val                 := regs(idx_q);

            for b in 0 to 3 loop

              if be_v(b) = '1' then
                nxt_val(8 * b + 7 downto 8 * b) := hwdata(8 * b + 7 downto 8 * b);
              end if;

            end loop;

            regs(idx_q) <= nxt_val;
          end if;
        end if;

        if hsel = '1' and hready = '1' and (htrans = HTRANS_NONSEQ or htrans = HTRANS_SEQ) then
          idx_in := to_integer(unsigned(haddr(5 downto 2)));
          oob_v  := (haddr(31 downto 6) /= (31 downto 6 => '0')) or (idx_in > 8);
          if oob_v then
            err_q     <= '1';
            hreadyout <= '0';
            hresp     <= HRESP_ERROR;
            act_q     <= '0';
            hrdata    <= (others => '0');
          else
            hreadyout <= '1';
            hresp     <= HRESP_OKAY;
            act_q     <= '1';
            wr_q      <= hwrite;
            adr_q     <= haddr;
            sz_q      <= hsize;
            if hwrite = '0' then
              if act_q = '1' and wr_q = '1' and hready = '1' and
                 to_integer(unsigned(adr_q(5 downto 2))) = idx_in and idx_in /= 3 then
                hrdata <= nxt_val;
              else
                hrdata <= regs(idx_in);
              end if;
            end if;
          end if;
        elsif hready = '1' then
          act_q     <= '0';
          hreadyout <= '1';
          hresp     <= HRESP_OKAY;
        end if;
      end if;
    end if;

  end process p_gpio_registers;

end architecture rtl;
