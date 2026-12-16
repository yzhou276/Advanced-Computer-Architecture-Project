----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 07/01/2024 01:17:16 AM
-- Design Name:
-- Module Name: vga_display_all_red_640_480_60fps - Behavioral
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
use work.vga_640_480_pkg.all;

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity vga_display_all_red_640_480_60fps is
    port (
        ---- INPUT
        DIS_EN          :   in std_logic;
        X_POS           :   in std_logic_vector(9 downto 0);
        Y_POS           :   in std_logic_vector(8 downto 0);

        ---- OUTPUT
        VGA_RED         :   out std_logic_vector(3 downto 0);
        VGA_GREEN       :   out std_logic_vector(3 downto 0);
        VGA_BLUE        :   out std_logic_vector(3 downto 0)

    );
end vga_display_all_red_640_480_60fps;

architecture Behavioral of vga_display_all_red_640_480_60fps is
    signal vga_red_state    :   std_logic   := '0';
    signal x_position       :   integer;
    signal y_position       :   integer;

    constant H_DISPLAY      :   integer :=  640;
    constant V_DISPLAY      :   integer :=  480;

begin
    x_position      <= to_integer(unsigned(X_POS));
    y_position      <= to_integer(unsigned(Y_POS));

    -- VGA_BLUE - blue is not used for all red screen
    VGA_BLUE        <= (others => '0');

    -- VGA_GREEN - green is not used for all red screen
    VGA_GREEN       <= (others => '0');

    -- VGA_RED
    -- Show red when HSYNC and VSYNC are in visiable area (DIS_EN = '1')
    vga_red_state   <= '1' when ((DIS_EN = '1') and ((x_position >= 0) and (x_position < H_DISPLAY)) and ((y_position >= 0) and (y_position < V_DISPLAY))) else '0';

    VGA_RED         <= (others => vga_red_state);

end Behavioral;
