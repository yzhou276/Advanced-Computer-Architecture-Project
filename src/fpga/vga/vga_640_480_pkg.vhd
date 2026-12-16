----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 07/05/2024 09:39:33 AM
-- Design Name:
-- Module Name: vga_640_480_pkg - Behavioral
-- Project Name:
-- Target Devices:
-- Tool Versions:
-- Description:
--
-- Dependencies:
--
-- Revision:
-- Revision 0.01 - File Created
-- Additional Comments:
--
----------------------------------------------------------------------------------


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.numeric_std.all;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

package vga_640_480_pkg is

    subtype COLOR_t is integer range 0 to 2;

    constant RED_COLOR      : COLOR_t   := 0;
    constant BLUE_COLOR     : COLOR_t   := 1;
    constant GREEN_COLOR    : COLOR_t   := 2;

    constant H_DISPLAY_PIXEL : integer := 640;
    constant V_DISPLAY_PIXEL : integer := 480;

end package vga_640_480_pkg;
