----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 07/05/2024 09:02:02 AM
-- Design Name:
-- Module Name: vga_display_single_color - Behavioral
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

entity vga_display_single_color is
    generic(
        H_DISPLAY_PIXEL :   integer := 640;
        V_DISPLAY_PIXEL :   integer := 480;
        COLOR           :   COLOR_t := RED_COLOR

    );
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
end vga_display_single_color;

architecture Behavioral of vga_display_single_color is
    signal vga_red_state    :   std_logic   := '0';
    signal vga_blue_state   :   std_logic   := '0';
    signal vga_green_state  :   std_logic   := '0';
    signal x_position       :   integer;
    signal y_position       :   integer;

begin
    x_position      <= to_integer(unsigned(X_POS));
    y_position      <= to_integer(unsigned(Y_POS));

    -- VGA_BLUE
    vga_blue_state   <= '1' when ((COLOR = BLUE_COLOR) and (DIS_EN = '1') and ((x_position >= 0) and (x_position < H_DISPLAY_PIXEL)) and ((y_position >= 0) and (y_position < V_DISPLAY_PIXEL))) else '0';
    VGA_BLUE         <= (others => vga_blue_state);

    -- VGA_GREEN
    vga_green_state <= '1' when ((COLOR = GREEN_COLOR) and (DIS_EN = '1') and ((x_position >= 0) and (x_position < H_DISPLAY_PIXEL)) and ((y_position >= 0) and (y_position < V_DISPLAY_PIXEL))) else '0';
    VGA_GREEN       <= (others => vga_green_state);

    -- VGA_RED
    vga_red_state   <= '1' when ((COLOR = RED_COLOR) and (DIS_EN = '1') and ((x_position >= 0) and (x_position < H_DISPLAY_PIXEL)) and ((y_position >= 0) and (y_position < V_DISPLAY_PIXEL))) else '0';
    VGA_RED         <= (others => vga_red_state);

end Behavioral;
