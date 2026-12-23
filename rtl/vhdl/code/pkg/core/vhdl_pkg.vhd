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
--              Package                                                       --
--              Hardware Description Language                                 --
--              Bus Interface                                                 --
--                                                                            --
--------------------------------------------------------------------------------

-- Copyright (c) 2017-2018 by the author(s)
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
  use ieee.math_real.all;

-- Unconstrained logic arrays and scalar reduction helpers.
package vhdl_pkg is

  ------------------------------------------------------------------------------
  -- Types
  ------------------------------------------------------------------------------
  -- Unconstrained one-dimensional array of std_logic_vector elements.

  type std_logic_matrix_t is array (natural range <>) of std_logic_vector;

  -- Unconstrained one-dimensional array of std_logic_matrix_t elements.

  type std_logic_3array_t is array (natural range <>) of std_logic_matrix_t;

  -- Unconstrained one-dimensional array of std_logic_3array_t elements.

  type std_logic_4array_t is array (natural range <>) of std_logic_3array_t;

  -- Unconstrained one-dimensional array of std_logic_4array_t elements.

  type std_logic_5array_t is array (natural range <>) of std_logic_4array_t;

  -- Unconstrained one-dimensional array of std_logic_5array_t elements.

  type std_logic_6array_t is array (natural range <>) of std_logic_5array_t;

  -- Unconstrained one-dimensional array of std_logic_6array_t elements.

  type std_logic_7array_t is array (natural range <>) of std_logic_6array_t;

  -- Unconstrained one-dimensional array of std_logic_7array_t elements.

  type std_logic_8array_t is array (natural range <>) of std_logic_7array_t;

  -- Unconstrained one-dimensional array of std_logic_8array_t elements.

  type std_logic_9array_t is array (natural range <>) of std_logic_8array_t;

  -- Unconstrained two-dimensional array of std_logic elements.

  type xy_std_logic_t is array (natural range <>, natural range <>) of std_logic;

  -- Unconstrained two-dimensional array of std_logic_vector elements.

  type xy_std_logic_vector_t is array (natural range <>, natural range <>) of std_logic_vector;

  -- Unconstrained two-dimensional array of std_logic_matrix_t elements.

  type xy_std_logic_matrix_t is array (natural range <>, natural range <>) of std_logic_matrix_t;

  -- Unconstrained two-dimensional array of std_logic_3array_t elements.

  type xy_std_logic_3array_t is array (natural range <>, natural range <>) of std_logic_3array_t;

  -- Unconstrained two-dimensional array of std_logic_4array_t elements.

  type xy_std_logic_4array_t is array (natural range <>, natural range <>) of std_logic_4array_t;

  -- Unconstrained two-dimensional array of std_logic_5array_t elements.

  type xy_std_logic_5array_t is array (natural range <>, natural range <>) of std_logic_5array_t;

  -- Unconstrained two-dimensional array of std_logic_6array_t elements.

  type xy_std_logic_6array_t is array (natural range <>, natural range <>) of std_logic_6array_t;

  -- Unconstrained two-dimensional array of std_logic_7array_t elements.

  type xy_std_logic_7array_t is array (natural range <>, natural range <>) of std_logic_7array_t;

  -- Unconstrained two-dimensional array of std_logic_8array_t elements.

  type xy_std_logic_8array_t is array (natural range <>, natural range <>) of std_logic_8array_t;

  -- Unconstrained two-dimensional array of std_logic_9array_t elements.

  type xy_std_logic_9array_t is array (natural range <>, natural range <>) of std_logic_9array_t;

  -- Unconstrained three-dimensional array of std_logic elements.

  type xyz_std_logic_t is array (natural range <>, natural range <>, natural range <>) of std_logic;

  -- Unconstrained three-dimensional array of std_logic_vector elements.

  type xyz_std_logic_vector_t is array (natural range <>, natural range <>, natural range <>) of std_logic_vector;

  -- Unconstrained three-dimensional array of std_logic_matrix_t elements.

  type xyz_std_logic_matrix_t is array (natural range <>, natural range <>, natural range <>) of std_logic_matrix_t;

  -- Unconstrained three-dimensional array of std_logic_3array_t elements.

  type xyz_std_logic_3array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_3array_t;

  -- Unconstrained three-dimensional array of std_logic_4array_t elements.

  type xyz_std_logic_4array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_4array_t;

  -- Unconstrained three-dimensional array of std_logic_5array_t elements.

  type xyz_std_logic_5array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_5array_t;

  -- Unconstrained three-dimensional array of std_logic_6array_t elements.

  type xyz_std_logic_6array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_6array_t;

  -- Unconstrained three-dimensional array of std_logic_7array_t elements.

  type xyz_std_logic_7array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_7array_t;

  -- Unconstrained three-dimensional array of std_logic_8array_t elements.

  type xyz_std_logic_8array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_8array_t;

  -- Unconstrained three-dimensional array of std_logic_9array_t elements.

  type xyz_std_logic_9array_t is array (natural range <>, natural range <>, natural range <>) of std_logic_9array_t;

  -- Convert a Boolean condition to a logic level.

  function to_stdlogic (
    -- Boolean condition to convert.
    input          : boolean
  ) return std_logic;
  -- Reduce the input vector to a single AND result.

  function reduce_and (
    -- Input bits to combine.
    reduce_and_in   : std_logic_vector
  ) return std_logic;
  -- Reduce the input vector to a single NAND result.

  function reduce_nand (
    -- Input bits to combine.
    reduce_nand_in : std_logic_vector
  ) return std_logic;
  -- Reduce the input vector to a single NOR result.

  function reduce_nor (
    -- Input bits to combine.
    reduce_nor_in   : std_logic_vector
  ) return std_logic;
  -- Reduce the input vector to a single OR result.

  function reduce_or (
    -- Input bits to combine.
    reduce_or_in     : std_logic_vector
  ) return std_logic;
  -- Reduce the input vector to a single XOR result.

  function reduce_xor (
    -- Input bits to combine.
    reduce_xor_in   : std_logic_vector
  ) return std_logic;
  -- Select the first operand for a positive selector.

  function ternary (
    -- Operands and selection parameters.
    a                  : integer;
    b : integer;
    selection : integer
  ) return integer;

end package vhdl_pkg;

-- Implement the shared logic operations.

package body vhdl_pkg is

  ------------------------------------------------------------------------------
  -- Functions
  ------------------------------------------------------------------------------
  -- Convert a Boolean condition to a logic level.

  function to_stdlogic (
    -- Boolean condition to convert.
    input : boolean
  ) return std_logic is
  begin

    if input then
      return('1');
    else
      return('0');
    end if;

  end function to_stdlogic;

  -- Reduce the input vector to a single AND result.

  function reduce_and (
    -- Input bits to combine.
    reduce_and_in : std_logic_vector
  ) return std_logic is

    -- Accumulator for the vector reduction.
    variable reduce_and_out : std_logic := '1';

  begin

    for i in reduce_and_in'range loop

      reduce_and_out := reduce_and_out and reduce_and_in(i);

    end loop;

    return reduce_and_out;

  end function reduce_and;

  -- Reduce the input vector to a single NAND result.

  function reduce_nand (
    -- Input bits to combine.
    reduce_nand_in : std_logic_vector
  ) return std_logic is
  begin

    return not reduce_and(reduce_nand_in);

  end function reduce_nand;

  -- Reduce the input vector to a single NOR result.

  function reduce_nor (
    -- Input bits to combine.
    reduce_nor_in : std_logic_vector
  ) return std_logic is

    -- Accumulator for the vector reduction.
    variable reduce_nor_out : std_logic := '0';

  begin

    for i in reduce_nor_in'range loop

      reduce_nor_out := reduce_nor_out or reduce_nor_in(i);

    end loop;

    return not reduce_nor_out;

  end function reduce_nor;

  -- Reduce the input vector to a single OR result.

  function reduce_or (
    -- Input bits to combine.
    reduce_or_in : std_logic_vector
  ) return std_logic is

    -- Accumulator for the vector reduction.
    variable reduce_or_out : std_logic := '0';

  begin

    for i in reduce_or_in'range loop

      reduce_or_out := reduce_or_out or reduce_or_in(i);

    end loop;

    return reduce_or_out;

  end function reduce_or;

  -- Reduce the input vector to a single XOR result.

  function reduce_xor (
    -- Input bits to combine.
    reduce_xor_in : std_logic_vector
  ) return std_logic is

    -- Accumulator for the vector reduction.
    variable reduce_xor_out : std_logic := '0';

  begin

    for i in reduce_xor_in'range loop

      reduce_xor_out := reduce_xor_out xor reduce_xor_in(i);

    end loop;

    return reduce_xor_out;

  end function reduce_xor;

  -- Select the first operand for a positive selector.

  function ternary (
    -- Operands and selection parameters.
    a         : integer;
    b         : integer;
    selection : integer
  ) return integer is
  begin

    if selection > 0 then
      return a;
    else
      return b;
    end if;

  end function ternary;

end package body vhdl_pkg;
