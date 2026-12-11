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
      Aresetn : Boolean := True;
      Awvalid, Awlock, Wvalid, Bready, Arvalid, Arlock, Rready : Boolean := False;
      Wlast : Boolean := True;
      Awaddr, Araddr, Wdata : Word := 0;
      Wstrb : Word := 15;
      Awlen, Arlen, Awid, Arid : Natural := 0;
      Awsize, Arsize : Natural := 2;
      Awburst, Arburst : Natural := 1;
   end record;

   type Bus_Output is record
      Awready, Wready, Arready, Bvalid, Rvalid, Rlast : Boolean := False;
      Bid, Rid, Bresp, Rresp : Natural := 0;
      Rdata : Word := 0;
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

   type Burst_State is record
      Active, Valid : Boolean := False;
      Start : Word := 0;
      Count : Positive := 1;
      Index, Size, Kind, Id, Response : Natural := 0;
   end record;

   type Port_State is record
      AW, AR : Burst_State;
      W_Full, Wlast : Boolean := False;
      Wdata, Wstrb : Word := 0;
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
