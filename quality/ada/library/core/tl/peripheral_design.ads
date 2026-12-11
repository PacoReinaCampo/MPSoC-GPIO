-- Copyright (c) 2020-2024 by the author(s)                                      --
--                                                                               --
-- Permission is hereby granted, free of charge, to any person obtaining a copy  --
-- of this software and associated documentation files (the "Software"), to deal --
-- in the Software without restriction, including without limitation the rights  --
-- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell     --
-- copies of the Software, and to permit persons to whom the Software is         --
-- furnished to do so, subject to the following conditions:                      --
--                                                                               --
-- The above copyright notice and this permission notice shall be included in    --
-- all copies or substantial portions of the Software.                           --
--                                                                               --
-- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR    --
-- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,      --
-- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE   --
-- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER        --
-- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, --
-- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN     --
-- THE SOFTWARE.                                                                 --
--                                                                               --
-- ============================================================================= --
-- Author(s):                                                                    --
--   Paco Reina Campo <pacoreinacampo@queenfield.tech>                           --
--                                                                               --

with Interfaces;

package Peripheral_Design is
   subtype Word is Interfaces.Unsigned_32;
   use type Word;

   Reg_Mode : constant Word := 0;
   Reg_Direction : constant Word := 4;
   Reg_Output : constant Word := 8;
   Reg_Input : constant Word := 12;
   Reg_Trigger_Type : constant Word := 16;
   Reg_Trigger_Low : constant Word := 20;
   Reg_Trigger_High : constant Word := 24;
   Reg_Trigger_Status : constant Word := 28;
   Reg_IRQ_Enable : constant Word := 32;

   Decode_Error : exception;
   Access_Error : exception;

   type Configuration is record
      Base_Address : Word := 0;
      Id_Width : Positive range 1 .. 16 := 4;
      GPIO_Width : Positive range 1 .. 32 := 32;
   end record;

   type Bus_Input is record
      A_Valid, A_Corrupt, D_Ready, Reset : Boolean := False;
      A_Opcode : Natural := 4;
      A_Param, A_Source : Natural := 0;
      A_Size : Natural := 2;
      A_Address, A_Data : Word := 0;
      A_Mask : Word := 15;
   end record;

   type Bus_Output is record
      A_Ready, D_Valid, D_Denied, D_Corrupt : Boolean := False;
      D_Opcode, D_Param, D_Size, D_Source, D_Sink : Natural := 0;
      D_Data : Word := 0;
   end record;

   type Core_Input is record
      GPIO_I : Word := 0;
   end record;

   type Core_Output is record
      GPIO_O, GPIO_OE : Word := 0;
      IRQ : Boolean := False;
   end record;

   type Model is private;

   --  Configure a fresh device and validate the address window.
   procedure Initialize (Device : in out Model; Config : Configuration := (others => <>));

   --  Return sampled bus and peripheral outputs, then advance one clock edge.
   procedure Tick
     (Device  : in out Model;
      Signals : Bus_Input;
      Inputs  : Core_Input;
      Reply   : out Bus_Output;
      Outputs : out Core_Output);

private

   type Port_State is record
      Response : Bus_Output;
   end record;

   type Core_State is record
      Mode, Direction, Latch : Word := 0;
      Sync_First, Sync_Level, Previous_Level : Word := 0;
      Edge_Mode, Low_Enable, High_Enable : Word := 0;
      Pending, IRQ_Enable, Events : Word := 0;
   end record;

   type Model is record
      Config : Configuration;
      Window : Interfaces.Unsigned_64 := 0;
      Port : Port_State;
      Core : Core_State;
   end record;
end Peripheral_Design;
