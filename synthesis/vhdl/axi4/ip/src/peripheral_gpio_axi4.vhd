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
--              General Purpose Input Output for MPSoC                        --
--              AMBA4 AXI4 Bus Interface                                      --
--                                                                            --
--------------------------------------------------------------------------------
-- Copyright (c) 2018-2025 by the author(s)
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

use work.peripheral_axi4_pkg.all;

entity peripheral_gpio_axi4 is
  generic (
    ID_WIDTH   : integer := 4;
    ADDR_WIDTH : integer := 32;
    DATA_WIDTH : integer := 32;
    STRB_WIDTH : integer := 4
  );
  port (
    -- Global Signals
    aclk     : in  std_logic;
    aresetn  : in  std_logic;

    -- Write Address Channel
    awid     : in  std_logic_vector(ID_WIDTH-1 downto 0);
    awaddr   : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
    awlen    : in  std_logic_vector(7 downto 0);
    awsize   : in  std_logic_vector(2 downto 0);
    awburst  : in  std_logic_vector(1 downto 0);
    awlock   : in  std_logic;
    awcache  : in  std_logic_vector(3 downto 0);
    awprot   : in  std_logic_vector(2 downto 0);
    awqos    : in  std_logic_vector(3 downto 0);
    awregion : in  std_logic_vector(3 downto 0);
    awvalid  : in  std_logic;
    awready  : out std_logic;

    -- Write Data Channel
    wdata    : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    wstrb    : in  std_logic_vector(STRB_WIDTH-1 downto 0);
    wlast    : in  std_logic;
    wvalid   : in  std_logic;
    wready   : out std_logic;

    -- Write Response Channel
    bid      : out std_logic_vector(ID_WIDTH-1 downto 0);
    bresp    : out std_logic_vector(1 downto 0);
    bvalid   : out std_logic;
    bready   : in  std_logic;

    -- Read Address Channel
    arid     : in  std_logic_vector(ID_WIDTH-1 downto 0);
    araddr   : in  std_logic_vector(ADDR_WIDTH-1 downto 0);
    arlen    : in  std_logic_vector(7 downto 0);
    arsize   : in  std_logic_vector(2 downto 0);
    arburst  : in  std_logic_vector(1 downto 0);
    arlock   : in  std_logic;
    arcache  : in  std_logic_vector(3 downto 0);
    arprot   : in  std_logic_vector(2 downto 0);
    arqos    : in  std_logic_vector(3 downto 0);
    arregion : in  std_logic_vector(3 downto 0);
    arvalid  : in  std_logic;
    arready  : out std_logic;

    -- Read Data Channel
    rid      : out std_logic_vector(ID_WIDTH-1 downto 0);
    rdata    : out std_logic_vector(DATA_WIDTH-1 downto 0);
    rresp    : out std_logic_vector(1 downto 0);
    rlast    : out std_logic;
    rvalid   : out std_logic;
    rready   : in  std_logic;

    -- Interrupt
    irq_o    : out std_logic;

    -- External GPIO Interface
    gpio_i   : in  std_logic_vector(DATA_WIDTH-1 downto 0);
    gpio_o   : out std_logic_vector(DATA_WIDTH-1 downto 0);
    gpio_oe  : out std_logic_vector(DATA_WIDTH-1 downto 0)
  );
end peripheral_gpio_axi4;

architecture rtl of peripheral_gpio_axi4 is
  ------------------------------------------------------------------------------
  -- Constants
  ------------------------------------------------------------------------------

  constant REG_MODE      : unsigned(3 downto 0) := "0000"; -- 0x00
  constant REG_DIRECTION : unsigned(3 downto 0) := "0001"; -- 0x04
  constant REG_OUTPUT    : unsigned(3 downto 0) := "0010"; -- 0x08
  constant REG_INPUT     : unsigned(3 downto 0) := "0011"; -- 0x0C
  constant REG_TR_TYPE   : unsigned(3 downto 0) := "0100"; -- 0x10
  constant REG_TR_LVL0   : unsigned(3 downto 0) := "0101"; -- 0x14
  constant REG_TR_LVL1   : unsigned(3 downto 0) := "0110"; -- 0x18
  constant REG_TR_STAT   : unsigned(3 downto 0) := "0111"; -- 0x1C
  constant REG_IRQ_ENA   : unsigned(3 downto 0) := "1000"; -- 0x20

  constant INPUT_STAGES : integer := 2;

  type w_state_t is (W_IDLE, W_DATA, W_RESP);
  type r_state_t is (R_IDLE, R_DATA);
  type input_stage_t is array (0 to INPUT_STAGES-1) of std_logic_vector(DATA_WIDTH-1 downto 0);

  ------------------------------------------------------------------------------
  -- Signals
  ------------------------------------------------------------------------------

  signal w_state     : w_state_t;
  signal awready_q   : std_logic;
  signal wready_q    : std_logic;
  signal bvalid_q    : std_logic;
  signal w_id_q      : std_logic_vector(ID_WIDTH-1 downto 0);
  signal w_addr_q    : std_logic_vector(ADDR_WIDTH-1 downto 0);
  signal w_rem_q     : unsigned(7 downto 0);
  signal w_size_q    : std_logic_vector(2 downto 0);
  signal w_len_q     : std_logic_vector(7 downto 0);
  signal w_burst_q   : std_logic_vector(1 downto 0);
  signal w_resp_q    : std_logic_vector(1 downto 0);

  signal r_state     : r_state_t;
  signal arready_q   : std_logic;
  signal rvalid_q    : std_logic;
  signal rlast_q     : std_logic;
  signal r_id_q      : std_logic_vector(ID_WIDTH-1 downto 0);
  signal r_addr_q    : std_logic_vector(ADDR_WIDTH-1 downto 0);
  signal r_rem_q     : unsigned(7 downto 0);
  signal r_size_q    : std_logic_vector(2 downto 0);
  signal r_len_q     : std_logic_vector(7 downto 0);
  signal r_burst_q   : std_logic_vector(1 downto 0);

  signal mode_reg            : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal dir_reg             : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal out_reg             : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal in_reg              : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_type_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_lvl0_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_lvl1_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_stat_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal irq_ena_reg         : std_logic_vector(DATA_WIDTH-1 downto 0);

  signal tr_in_dly_reg       : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_rising_edge_reg  : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_falling_edge_reg : std_logic_vector(DATA_WIDTH-1 downto 0);
  signal tr_status           : std_logic_vector(DATA_WIDTH-1 downto 0);

  signal input_regs          : input_stage_t;

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------

  -- INCR aligns the next beat. WRAP keeps the upper address bits unchanged.
  function next_addr (
    addr_i  : std_logic_vector(ADDR_WIDTH-1 downto 0);
    size_i  : std_logic_vector(2 downto 0);
    len_i   : std_logic_vector(7 downto 0);
    burst_i : std_logic_vector(1 downto 0)
  ) return std_logic_vector is
    variable step : unsigned(ADDR_WIDTH-1 downto 0);
    variable mask : unsigned(ADDR_WIDTH-1 downto 0);
    variable incr : unsigned(ADDR_WIDTH-1 downto 0);
  begin
    step := shift_left(to_unsigned(1, ADDR_WIDTH), to_integer(unsigned(size_i)));
    mask := shift_left(resize(unsigned(len_i), ADDR_WIDTH), to_integer(unsigned(size_i)));
    incr := (unsigned(addr_i) or (step - 1)) + 1;
    case burst_i is
      when AXI_BURST_TYPE_INCR => return std_logic_vector(incr);
      when AXI_BURST_TYPE_WRAP => return std_logic_vector((unsigned(addr_i) and not mask) or (incr and mask));
      when others              => return addr_i;
    end case;
  end function next_addr;

  function is_oob (addr_i : std_logic_vector(ADDR_WIDTH-1 downto 0)) return boolean is
    constant ZERO_HI : std_logic_vector(ADDR_WIDTH-1 downto 6) := (others => '0');
  begin
    return (addr_i(ADDR_WIDTH-1 downto 6) /= ZERO_HI) or (unsigned(addr_i(5 downto 2)) > REG_IRQ_ENA);
  end function is_oob;

  function apply_strb (
    orig_val : std_logic_vector(DATA_WIDTH-1 downto 0);
    new_val  : std_logic_vector(DATA_WIDTH-1 downto 0);
    strb_i   : std_logic_vector(STRB_WIDTH-1 downto 0)
  ) return std_logic_vector is
    variable res : std_logic_vector(DATA_WIDTH-1 downto 0);
  begin
    res := orig_val;
    for idx in 0 to STRB_WIDTH-1 loop
      if strb_i(idx) = '1' then
        res(idx*8+7 downto idx*8) := new_val(idx*8+7 downto idx*8);
      end if;
    end loop;
    return res;
  end function apply_strb;

  function apply_w1c (
    orig_val : std_logic_vector(DATA_WIDTH-1 downto 0);
    new_val  : std_logic_vector(DATA_WIDTH-1 downto 0);
    strb_i   : std_logic_vector(STRB_WIDTH-1 downto 0)
  ) return std_logic_vector is
    variable res : std_logic_vector(DATA_WIDTH-1 downto 0);
  begin
    res := orig_val;
    for idx in 0 to STRB_WIDTH-1 loop
      if strb_i(idx) = '1' then
        res(idx*8+7 downto idx*8) := orig_val(idx*8+7 downto idx*8) and not new_val(idx*8+7 downto idx*8);
      end if;
    end loop;
    return res;
  end function apply_w1c;

  function read_reg_mux (
    idx_i   : unsigned(3 downto 0);
    m_reg   : std_logic_vector(DATA_WIDTH-1 downto 0);
    d_reg   : std_logic_vector(DATA_WIDTH-1 downto 0);
    o_reg   : std_logic_vector(DATA_WIDTH-1 downto 0);
    i_reg   : std_logic_vector(DATA_WIDTH-1 downto 0);
    tt_reg  : std_logic_vector(DATA_WIDTH-1 downto 0);
    tl0_reg : std_logic_vector(DATA_WIDTH-1 downto 0);
    tl1_reg : std_logic_vector(DATA_WIDTH-1 downto 0);
    ts_reg  : std_logic_vector(DATA_WIDTH-1 downto 0);
    ie_reg  : std_logic_vector(DATA_WIDTH-1 downto 0)
  ) return std_logic_vector is
    constant ZERO_DATA : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0');
  begin
    case idx_i is
      when REG_MODE      => return m_reg;
      when REG_DIRECTION => return d_reg;
      when REG_OUTPUT    => return o_reg;
      when REG_INPUT     => return i_reg;
      when REG_TR_TYPE   => return tt_reg;
      when REG_TR_LVL0   => return tl0_reg;
      when REG_TR_LVL1   => return tl1_reg;
      when REG_TR_STAT   => return ts_reg;
      when REG_IRQ_ENA   => return ie_reg;
      when others        => return ZERO_DATA;
    end case;
  end function read_reg_mux;

  function or_reduce_slv (v : std_logic_vector) return std_logic is
    variable r : std_logic := '0';
  begin
    for idx in v'range loop
      r := r or v(idx);
    end loop;
    return r;
  end function or_reduce_slv;

begin

  awready <= awready_q;
  wready  <= wready_q;
  bvalid  <= bvalid_q;
  arready <= arready_q;
  rvalid  <= rvalid_q;
  rlast   <= rlast_q;

  -- AXI4 Write Channel FSM & Register Writes
  write_proc : process (aclk, aresetn)
  begin
    if aresetn = '0' then
      w_state     <= W_IDLE;
      awready_q   <= '1';
      wready_q    <= '0';
      bvalid_q    <= '0';
      bid         <= (others => '0');
      bresp       <= AXI_RESPONSE_OKAY;
      w_id_q      <= (others => '0');
      w_addr_q    <= (others => '0');
      w_rem_q     <= (others => '0');
      w_size_q    <= (others => '0');
      w_len_q     <= (others => '0');
      w_burst_q   <= AXI_BURST_TYPE_INCR;
      w_resp_q    <= AXI_RESPONSE_OKAY;

      mode_reg    <= (others => '0');
      dir_reg     <= (others => '0');
      out_reg     <= (others => '0');
      tr_type_reg <= (others => '0');
      tr_lvl0_reg <= (others => '0');
      tr_lvl1_reg <= (others => '0');
      tr_stat_reg <= (others => '0');
      irq_ena_reg <= (others => '0');
    elsif rising_edge(aclk) then
      tr_stat_reg <= tr_stat_reg or tr_status;

      case w_state is
        when W_IDLE =>
          awready_q <= '1';
          wready_q  <= '0';
          bvalid_q  <= '0';
          if awvalid = '1' and awready_q = '1' then
            awready_q <= '0';
            wready_q  <= '1';
            w_id_q    <= awid;
            w_addr_q  <= awaddr;
            w_rem_q   <= unsigned(awlen);
            w_size_q  <= awsize;
            w_len_q   <= awlen;
            w_burst_q <= awburst;
            w_resp_q  <= AXI_RESPONSE_OKAY;
            w_state   <= W_DATA;
          end if;

        when W_DATA =>
          if wvalid = '1' and wready_q = '1' then
            if is_oob(w_addr_q) then
              w_resp_q <= AXI_RESPONSE_SLAVE_ERROR;
            else
              case unsigned(w_addr_q(5 downto 2)) is
                when REG_MODE      => mode_reg    <= apply_strb(mode_reg, wdata, wstrb);
                when REG_DIRECTION => dir_reg     <= apply_strb(dir_reg, wdata, wstrb);
                when REG_OUTPUT |
                     REG_INPUT     => out_reg     <= apply_strb(out_reg, wdata, wstrb);
                when REG_TR_TYPE   => tr_type_reg <= apply_strb(tr_type_reg, wdata, wstrb);
                when REG_TR_LVL0   => tr_lvl0_reg <= apply_strb(tr_lvl0_reg, wdata, wstrb);
                when REG_TR_LVL1   => tr_lvl1_reg <= apply_strb(tr_lvl1_reg, wdata, wstrb);
                when REG_TR_STAT   => tr_stat_reg <= apply_w1c(tr_stat_reg, wdata, wstrb) or tr_status;
                when REG_IRQ_ENA   => irq_ena_reg <= apply_strb(irq_ena_reg, wdata, wstrb);
                when others        => null;
              end case;
            end if;

            if wlast = '1' or w_rem_q = 0 then
              wready_q <= '0';
              bvalid_q <= '1';
              bid      <= w_id_q;
              if is_oob(w_addr_q) then
                bresp <= AXI_RESPONSE_SLAVE_ERROR;
              else
                bresp <= w_resp_q;
              end if;
              w_state <= W_RESP;
            else
              w_rem_q <= w_rem_q - 1;
              w_addr_q <= next_addr(w_addr_q, w_size_q, w_len_q, w_burst_q);
            end if;
          end if;

        when W_RESP =>
          if bvalid_q = '1' and bready = '1' then
            bvalid_q  <= '0';
            awready_q <= '1';
            w_state   <= W_IDLE;
          end if;
      end case;
    end if;
  end process write_proc;

  -- AXI4 Read Channel FSM
  read_proc : process (aclk, aresetn)
  begin
    if aresetn = '0' then
      r_state   <= R_IDLE;
      arready_q <= '1';
      rvalid_q  <= '0';
      rid       <= (others => '0');
      rdata     <= (others => '0');
      rresp     <= AXI_RESPONSE_OKAY;
      rlast_q   <= '0';
      r_id_q    <= (others => '0');
      r_addr_q  <= (others => '0');
      r_rem_q   <= (others => '0');
      r_size_q  <= (others => '0');
      r_len_q   <= (others => '0');
      r_burst_q <= AXI_BURST_TYPE_INCR;
    elsif rising_edge(aclk) then
      case r_state is
        when R_IDLE =>
          arready_q <= '1';
          rvalid_q  <= '0';
          rlast_q   <= '0';
          if arvalid = '1' and arready_q = '1' then
            arready_q <= '0';
            rvalid_q  <= '1';
            rid       <= arid;
            r_id_q    <= arid;
            r_addr_q  <= next_addr(araddr, arsize, arlen, arburst);
            r_rem_q   <= unsigned(arlen);
            r_size_q  <= arsize;
            r_len_q   <= arlen;
            r_burst_q <= arburst;
            if unsigned(arlen) = 0 then
              rlast_q <= '1';
            else
              rlast_q <= '0';
            end if;
            if is_oob(araddr) then
              rdata <= (others => '0');
              rresp <= AXI_RESPONSE_SLAVE_ERROR;
            else
              rdata <= read_reg_mux(unsigned(araddr(5 downto 2)), mode_reg, dir_reg, out_reg, in_reg,
                                    tr_type_reg, tr_lvl0_reg, tr_lvl1_reg, tr_stat_reg, irq_ena_reg);
              rresp <= AXI_RESPONSE_OKAY;
            end if;
            r_state <= R_DATA;
          end if;

        when R_DATA =>
          if rvalid_q = '1' and rready = '1' then
            if rlast_q = '1' or r_rem_q = 0 then
              rvalid_q  <= '0';
              rlast_q   <= '0';
              arready_q <= '1';
              r_state   <= R_IDLE;
            else
              r_rem_q <= r_rem_q - 1;
              if r_rem_q = 1 then
                rlast_q <= '1';
              else
                rlast_q <= '0';
              end if;
              rid <= r_id_q;
              if is_oob(r_addr_q) then
                rdata <= (others => '0');
                rresp <= AXI_RESPONSE_SLAVE_ERROR;
              else
                rdata <= read_reg_mux(unsigned(r_addr_q(5 downto 2)), mode_reg, dir_reg, out_reg, in_reg,
                                      tr_type_reg, tr_lvl0_reg, tr_lvl1_reg, tr_stat_reg, irq_ena_reg);
                rresp <= AXI_RESPONSE_OKAY;
              end if;
              r_addr_q <= next_addr(r_addr_q, r_size_q, r_len_q, r_burst_q);
            end if;
          end if;
      end case;
    end if;
  end process read_proc;

  -- Input synchroniser stages
  input_sync_proc : process (aclk, aresetn)
  begin
    if aresetn = '0' then
      for n in 0 to INPUT_STAGES-1 loop
        input_regs(n) <= (others => '0');
      end loop;
      in_reg <= (others => '0');
    elsif rising_edge(aclk) then
      for n in 0 to INPUT_STAGES-1 loop
        if n = 0 then
          input_regs(n) <= gpio_i;
        else
          input_regs(n) <= input_regs(n-1);
        end if;
      end loop;
      in_reg <= input_regs(INPUT_STAGES-1);
    end if;
  end process input_sync_proc;

  -- Push-pull / open-drain outputs
  gpio_out_proc : process (aclk, aresetn)
  begin
    if aresetn = '0' then
      gpio_o  <= (others => '0');
      gpio_oe <= (others => '0');
    elsif rising_edge(aclk) then
      for n in 0 to DATA_WIDTH-1 loop
        if mode_reg(n) = '1' then
          gpio_o(n)  <= '0';
          gpio_oe(n) <= dir_reg(n) and not out_reg(n);
        else
          gpio_o(n)  <= out_reg(n);
          gpio_oe(n) <= dir_reg(n);
        end if;
      end loop;
    end if;
  end process gpio_out_proc;

  -- Trigger edge detection
  edge_det_proc : process (aclk, aresetn)
  begin
    if aresetn = '0' then
      tr_in_dly_reg       <= (others => '0');
      tr_rising_edge_reg  <= (others => '0');
      tr_falling_edge_reg <= (others => '0');
    elsif rising_edge(aclk) then
      tr_in_dly_reg       <= in_reg;
      tr_rising_edge_reg  <= in_reg and not tr_in_dly_reg;
      tr_falling_edge_reg <= tr_in_dly_reg and not in_reg;
    end if;
  end process edge_det_proc;

  tr_status_proc : process (tr_type_reg, tr_lvl0_reg, tr_lvl1_reg, in_reg, tr_falling_edge_reg, tr_rising_edge_reg)
  begin
    for n in 0 to DATA_WIDTH-1 loop
      if tr_type_reg(n) = '1' then
        tr_status(n) <= (tr_lvl0_reg(n) and tr_falling_edge_reg(n)) or (tr_lvl1_reg(n) and tr_rising_edge_reg(n));
      else
        tr_status(n) <= (tr_lvl0_reg(n) and not in_reg(n)) or (tr_lvl1_reg(n) and in_reg(n));
      end if;
    end loop;
  end process tr_status_proc;

  -- Interrupt output
  irq_proc : process (aclk, aresetn)
  begin
    if aresetn = '0' then
      irq_o <= '0';
    elsif rising_edge(aclk) then
      irq_o <= or_reduce_slv(irq_ena_reg and tr_stat_reg);
    end if;
  end process irq_proc;

end rtl;
