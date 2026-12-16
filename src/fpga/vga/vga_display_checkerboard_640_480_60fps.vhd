----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 07/05/2024 10:51:44 AM
-- Design Name:
-- Module Name: vga_display_checkerboard_640_480_60fps - Behavioral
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

entity vga_display_checkerboard_640_480_60fps is
    generic(
        H_DISPLAY_PIXEL :   integer := 640;
        V_DISPLAY_PIXEL :   integer := 480;
        X_START         :   integer := 0;
        Y_START         :   integer := 0;
        X_MAX           :   integer := 20;
        Y_MAX           :   integer := 15
    );
    port (
        ---- INPUT
        -- Global Clock
        CLK100MHZ       :   in  std_logic;
        -- reset
        RESET           :   in  std_logic;
        -- visible flag, (x, y) coordinate on the grid, (0,0) indices top-left
        DIS_EN          :   in  std_logic;
        X_POS           :   in  std_logic_vector(9 downto 0);
        Y_POS           :   in  std_logic_vector(8 downto 0);
        -- red square control signals
        MOVE_UP         :   in  std_logic;
        MOVE_DOWN       :   in  std_logic;
        MOVE_LEFT       :   in  std_logic;
        MOVE_RIGHT      :   in  std_logic;

        ---- OUTPUT
        -- VGA RGB outputs
        VGA_RED         :   out std_logic_vector(3 downto 0);
        VGA_GREEN       :   out std_logic_vector(3 downto 0);
        VGA_BLUE        :   out std_logic_vector(3 downto 0);
        -- red square coordinate on the 20 x 15 checker board, RED_X is [0, 20) and RED_Y is [0, 15)
        RED_X           :   out std_logic_vector(7 downto 0);
        RED_Y           :   out std_logic_vector(7 downto 0)

    );
end vga_display_checkerboard_640_480_60fps;

architecture Behavioral of vga_display_checkerboard_640_480_60fps is
    signal vga_red_state    :   std_logic   := '0';
    signal vga_blue_state   :   std_logic   := '0';
    signal vga_green_state  :   std_logic   := '0';
    -- pixel coordinate of VGA screen
    signal x_position       :   integer;
    signal y_position       :   integer;
    -- determine the color of current checkboard pixel (blue or green). The red square can be sitting on top of current grid, which has higher display priority (we will use the "redpiece_key" signal to check this condition)
    signal checkerboard_key :   std_logic;

    -- red square coordinate in term of grid
    signal red_x_pos        :   integer range 0 to 20 :=  X_START;
    signal red_y_pos        :   integer range 0 to 15 :=  Y_START;
    -- grid coordinate being screened by VGA signals
    signal cur_grid_x       :   integer range 0 to 20;
    signal cur_grid_y       :   integer range 0 to 15;
    -- flag indicate whether the red square on the grid being screened
    signal redpiece_key     :   std_logic;

begin
    -- convert the signals into unsigned integers
    x_position          <= to_integer(unsigned(X_POS));
    y_position          <= to_integer(unsigned(Y_POS));

    -- we can calculate the x,y coordinate of current grid by dividing current pixel by 32, which is equivalent to left shift the pixel register by 5 bits
    -- ex. pixel (320, 240) is in grid (320/32 = 10, 240/32 = 7)
    -- we can achieve the same left shift effect by decoding the [MSB, 5] bits
    cur_grid_x          <= to_integer(unsigned(X_POS(9 downto 5)));
    cur_grid_y          <= to_integer(unsigned(Y_POS(8 downto 5)));

    -- the checker board grids are green when (grid_x % 2) == (grid_y % 2), meaning both grid_x and grid_y are odd or even
    -- the checker board grids are blue when (grid_x % 2) != (grid_y % 2), meaning only grid_x or grid_y is odd/even exclusively
    -- the color condition can be determined by XORing the parity bit of grid_x or grid_y, where the LSB of grid_x and grid_y,
    -- or bit 5 of pixel_x and pixel y represents the parity of these two values.
    checkerboard_key    <= X_POS(5) xor Y_POS(5);

    -- we can determine whether the red square is on top of the screening grid by comparing grid_x and grid_y to red square (x,y)
    redpiece_key        <= '1' when (cur_grid_x = red_x_pos) and (cur_grid_y = red_y_pos) else '0';

    -- VGA RGB ctrl logic
    -- display a blank screen when the VGA sync signals are not in the visible zone
    -- displaying the red square has the highest priority (redpiece_key = '1')
    -- display blue/green grid based on grid_x and grid_y values (checkerboard_key = '1' displays blue, else displays green)
    vga_blue_state_p: process (DIS_EN, x_position, y_position, checkerboard_key, redpiece_key) begin
        if DIS_EN = '0' then
            vga_blue_state  <= '0';
            vga_red_state   <= '0';
            vga_green_state <= '0';
        else
            -- this conditional check verifies when pixel_x and pixel_y are in the visible zone
            if ((x_position >= 0) and (x_position < H_DISPLAY_PIXEL)) and ((y_position >= 0) and (y_position < V_DISPLAY_PIXEL)) then
                if redpiece_key = '1' then
                    vga_blue_state      <= '0';
                    vga_green_state     <= '0';
                    vga_red_state       <= '1';
                elsif checkerboard_key = '1' then
                    vga_blue_state      <= '1';
                    vga_green_state     <= '0';
                    vga_red_state       <= '0';
                else
                    vga_blue_state      <= '0';
                    vga_green_state     <= '1';
                    vga_red_state       <= '0';
                end if;
            else
                vga_red_state   <= '0';
                vga_blue_state  <= '0';
                vga_green_state <= '0';
            end if;
        end if;
    end process;

    -- red square movement control logic
    -- moves the red square based on the moving signals
    -- wrap the piece around the checkerboard when the piece goes
    -- out-of-bound
    red_ctrl : process (CLK100MHZ, RESET)
    begin
        if RESET = '1' then
            red_x_pos <= X_START;
            red_y_pos <= Y_START;
        elsif rising_edge(CLK100MHZ) then
            if MOVE_UP = '1' then
                if red_y_pos > 0 then
                    red_y_pos <= red_y_pos - 1;
                else
                    red_y_pos <= Y_MAX - 1;
                end if;

            elsif MOVE_DOWN = '1' then
                if red_y_pos < (Y_MAX - 1) then
                    red_y_pos <= red_y_pos + 1;
                else
                    red_y_pos <= 0;
                end if;

            elsif MOVE_LEFT = '1' then
                if red_x_pos > 0 then
                    red_x_pos <= red_x_pos - 1;
                else
                    red_x_pos <= X_MAX - 1;
                end if;

            elsif MOVE_RIGHT = '1' then
                if red_x_pos < (X_MAX - 1) then
                    red_x_pos <= red_x_pos + 1;
                else
                    red_x_pos <= 0;
                end if;
            else
                red_x_pos <= red_x_pos;
                red_y_pos <= red_y_pos;
            end if;
        end if;
    end process;

    -- output assignment
    VGA_BLUE            <= (others => vga_blue_state);
    VGA_GREEN           <= (others => vga_green_state);
    VGA_RED             <= (others => vga_red_state);
    RED_X               <= std_logic_vector(to_unsigned(red_x_pos, RED_X'length));
    RED_Y               <= std_logic_vector(to_unsigned(red_y_pos, RED_Y'length));

end Behavioral;
