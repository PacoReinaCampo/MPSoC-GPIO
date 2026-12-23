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
--              TileLink TL-UL Bus Interface                  --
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
  use work.peripheral_tl_pkg.all;

-- Publish the TileLink GPIO controller reference interface.
package peripheral_osvvm_model_pkg is

  component peripheral_osvvm_model is
    port (
      -- TileLink clock, reset and transfer signals.
      clk       : in    std_logic;
      rst_n     : in    std_logic;
      a_valid   : in    std_logic;
      a_ready   : out   std_logic;
      a_opcode  : in    std_logic_vector(2 downto 0);
      a_param   : in    std_logic_vector(2 downto 0);
      a_size    : in    std_logic_vector(TL_SIZE_WIDTH - 1 downto 0);
      a_source  : in    std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
      a_address : in    std_logic_vector(TL_ADDR_WIDTH - 1 downto 0);
      a_mask    : in    std_logic_vector(TL_MASK_WIDTH - 1 downto 0);
      a_data    : in    std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
      a_corrupt : in    std_logic;
      d_valid   : out   std_logic;
      d_ready   : in    std_logic;
      d_opcode  : out   std_logic_vector(2 downto 0);
      d_param   : out   std_logic_vector(1 downto 0);
      d_size    : out   std_logic_vector(TL_SIZE_WIDTH - 1 downto 0);
      d_source  : out   std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
      d_sink    : out   std_logic;
      d_denied  : out   std_logic;
      d_data    : out   std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
      d_corrupt : out   std_logic;
      irq_o     : out   std_logic;
      gpio_i    : in    std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
      gpio_o    : out   std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
      gpio_oe   : out   std_logic_vector(TL_DATA_WIDTH - 1 downto 0)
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

-- Implement the shared TileLink verification helpers.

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
  use work.peripheral_tl_pkg.all;

-- Provide reference outputs for the TileLink GPIO controller checks.

entity peripheral_osvvm_model is
  port (
    -- TileLink clock, reset and transfer signals.
    clk       : in    std_logic;
    rst_n     : in    std_logic;
    a_valid   : in    std_logic;
    a_ready   : out   std_logic;
    a_opcode  : in    std_logic_vector(2 downto 0);
    a_param   : in    std_logic_vector(2 downto 0);
    a_size    : in    std_logic_vector(TL_SIZE_WIDTH - 1 downto 0);
    a_source  : in    std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
    a_address : in    std_logic_vector(TL_ADDR_WIDTH - 1 downto 0);
    a_mask    : in    std_logic_vector(TL_MASK_WIDTH - 1 downto 0);
    a_data    : in    std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
    a_corrupt : in    std_logic;
    d_valid   : out   std_logic;
    d_ready   : in    std_logic;
    d_opcode  : out   std_logic_vector(2 downto 0);
    d_param   : out   std_logic_vector(1 downto 0);
    d_size    : out   std_logic_vector(TL_SIZE_WIDTH - 1 downto 0);
    d_source  : out   std_logic_vector(TL_SOURCE_WIDTH - 1 downto 0);
    d_sink    : out   std_logic;
    d_denied  : out   std_logic;
    d_data    : out   std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
    d_corrupt : out   std_logic;
    irq_o     : out   std_logic;
    gpio_i    : in    std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
    gpio_o    : out   std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
    gpio_oe   : out   std_logic_vector(TL_DATA_WIDTH - 1 downto 0)
  );
end entity peripheral_osvvm_model;

-- Decode register accesses and update the pin and interrupt state.

architecture rtl of peripheral_osvvm_model is

  -- GPIO register words indexed by the decoded address.

  type reg_file_t is array (0 to 8) of std_logic_vector(TL_DATA_WIDTH - 1 downto 0);

  -- GPIO register bank and input history.
  signal regs      : reg_file_t                                   := (others => (others => '0'));
  signal sync0     : std_logic_vector(TL_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal sync1     : std_logic_vector(TL_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal dly       : std_logic_vector(TL_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal r_edge    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal f_edge    : std_logic_vector(TL_DATA_WIDTH - 1 downto 0) := (others => '0');
  signal d_valid_q : std_logic                                    := '0';

begin

  a_ready <= not d_valid_q;
  d_valid <= d_valid_q;

  -- Update register contents, pin outputs and interrupt status.
  p_gpio_registers : process (clk, rst_n)

    -- Register index and intermediate transfer values.
    variable idx_v : integer;
    variable oob_v : boolean;
    variable tr_st : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
    variable val_v : std_logic_vector(TL_DATA_WIDTH - 1 downto 0);
    variable irq_v : std_logic;

  begin

    if rst_n = '0' then
      regs      <= (others => (others => '0'));
      sync0     <= (others => '0');
      sync1     <= (others => '0');
      dly       <= (others => '0');
      r_edge    <= (others => '0');
      f_edge    <= (others => '0');
      d_valid_q <= '0';
      d_opcode  <= OPCODE_TL_D_ACCESS_ACK;
      d_param   <= "00";
      d_size    <= (others => '0');
      d_source  <= (others => '0');
      d_sink    <= '0';
      d_denied  <= '0';
      d_data    <= (others => '0');
      d_corrupt <= '0';
      gpio_o    <= (others => '0');
      gpio_oe   <= (others => '0');
      irq_o     <= '0';
    elsif rising_edge(clk) then

      for n in 0 to TL_DATA_WIDTH - 1 loop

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

      for n in 0 to TL_DATA_WIDTH - 1 loop

        if regs(0)(n) = '1' then
          gpio_o(n)  <= '0';
          gpio_oe(n) <= regs(1)(n) and not regs(2)(n);
        else
          gpio_o(n)  <= regs(2)(n);
          gpio_oe(n) <= regs(1)(n);
        end if;

      end loop;

      irq_v := '0';

      for n in 0 to TL_DATA_WIDTH - 1 loop

        irq_v := irq_v or (regs(8)(n) and regs(7)(n));

      end loop;

      irq_o <= irq_v;

      if d_valid_q = '1' and d_ready = '1' then
        d_valid_q <= '0';
      end if;

      if a_valid = '1' and d_valid_q = '0' then
        idx_v     := to_integer(unsigned(a_address(5 downto 2)));
        oob_v     := (a_address(TL_ADDR_WIDTH - 1 downto 6) /= (TL_ADDR_WIDTH - 1 downto 6 => '0')) or (idx_v > 8);
        d_valid_q <= '1';
        d_param   <= "00";
        d_size    <= a_size;
        d_source  <= a_source;
        d_sink    <= '0';

        case a_opcode is

          when OPCODE_TL_A_PUT_FULL_DATA | OPCODE_TL_A_PUT_PARTIAL_DATA =>

            d_opcode  <= OPCODE_TL_D_ACCESS_ACK;
            d_data    <= (others => '0');
            d_corrupt <= '0';
            if oob_v or a_corrupt = '1' then
              d_denied <= '1';
            else
              d_denied <= '0';
              if idx_v = 7 then
                val_v := regs(7);

                for b in 0 to TL_MASK_WIDTH - 1 loop

                  if a_mask(b) = '1' then
                    val_v(8 * b + 7 downto 8 * b) := regs(7)(8 * b + 7 downto 8 * b) and not a_data(8 * b + 7 downto 8 * b);
                  end if;

                end loop;

                regs(7) <= val_v or tr_st;
              else
                if idx_v = 3 then idx_v := 2; end if;
                val_v                   := regs(idx_v);

                for b in 0 to TL_MASK_WIDTH - 1 loop

                  if a_mask(b) = '1' then
                    val_v(8 * b + 7 downto 8 * b) := a_data(8 * b + 7 downto 8 * b);
                  end if;

                end loop;

                regs(idx_v) <= val_v;
              end if;
            end if;

          when OPCODE_TL_A_GET =>

            d_opcode <= OPCODE_TL_D_ACCESS_ACK_DATA;
            if oob_v or a_corrupt = '1' then
              d_denied  <= '1';
              d_corrupt <= '1';
              d_data    <= (others => '0');
            else
              d_denied  <= '0';
              d_corrupt <= '0';
              d_data    <= regs(idx_v);
            end if;

          when others =>

            d_opcode  <= OPCODE_TL_D_ACCESS_ACK;
            d_denied  <= '1';
            d_corrupt <= '0';
            d_data    <= (others => '0');

        end case;

      end if;
    end if;

  end process p_gpio_registers;

end architecture rtl;
