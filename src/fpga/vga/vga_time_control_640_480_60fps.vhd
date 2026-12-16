----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 06/30/2024 12:28:44 AM
-- Design Name:
-- Module Name: vga_sync_counter - Behavioral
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
----------------------------------------------------------------------------------
--  VSYNC/HSYNC timing
--  NOTE: PIXEL_STROBE = 25MHZ (25% DC)
--  0                                                                                          END_OF_SYNC
--  _____________________________________________________________________               _______
--                                                                       |_____________|
--  |                                                                 |  |             |      |
--                                DISPLAY                              FP       PW        BP
--  H_DUR(#PIXEL_STROBE)          640                                  16       96        48                TOTAL: 800
--  V_DUR(#HSYNC/PIXEL_STROBE)    480/384,000                       10/8000    2/1600     29/23200          TOTAL: 521/416,800 (This is also the duration of one frame ~ 416,800/(25MHZ) = 16.7 ms)
--
----------------------------------------------------------------------------------

entity vga_time_control_640_480_60fps is
    port
    (
        ---- INPUT
        -- Global Clock
        CLK100MHZ       :   in  std_logic;
        -- Pixel Enable Pulse
        PIXEL_EN25MHZ   :   in  std_logic;
        -- reset
        RESET           :   in  std_logic;

        ---- OUTPUT
        -- HSYNC
        HSYNC           :   out std_logic;
        -- VSYNC
        VSYNC           :   out std_logic;
        -- Display_en : indicate the pixels are valid
        DIS_EN          :   out std_logic;
        -- Pixel X_pos
        X_POS           :   out std_logic_vector(9 downto 0);
        -- Pixel Y_pos
        Y_POS           :   out std_logic_vector(8 downto 0)

    );
end vga_time_control_640_480_60fps;

architecture rtl of vga_time_control_640_480_60fps is
    constant H_SYNC_PULSE           :   integer :=  800;
    constant H_DISPLAY              :   integer :=  640;
    constant H_SYNC_WIDTH           :   integer :=  96;
    constant H_FRONT_PORCH          :   integer :=  16;
    constant H_BACK_PORCH           :   integer :=  48;
    constant H_DISPLAY_START        :   integer :=  H_SYNC_PULSE - H_DISPLAY - H_SYNC_WIDTH - H_FRONT_PORCH - H_BACK_PORCH;
    constant H_DISPLAY_END          :   integer :=  H_SYNC_PULSE - H_SYNC_WIDTH - H_FRONT_PORCH - H_BACK_PORCH;


    constant V_SYNC_PULSE           :   integer :=  521;
    constant V_DISPLAY              :   integer :=  480;
    constant V_SYNC_WIDTH           :   integer :=  2;
    constant V_FRONT_PORCH          :   integer :=  10;
    constant V_BACK_PORCH           :   integer :=  29;
    constant V_DISPLAY_START        :   integer :=  V_SYNC_PULSE - V_DISPLAY - V_SYNC_WIDTH - V_FRONT_PORCH - V_BACK_PORCH;
    constant V_DISPLAY_END          :   integer :=  V_SYNC_PULSE - V_SYNC_WIDTH - V_FRONT_PORCH - V_BACK_PORCH;

    signal h_sync_cnt      :    integer range 0 to H_SYNC_PULSE  :=  0;
    signal v_sync_cnt      :    integer range 0 to V_SYNC_PULSE  :=  0;
    signal h_display_en    :    std_logic;
    signal v_display_en    :    std_logic;
begin

        hv_sync_cnt_p: process(CLK100MHZ, RESET)
        begin
            -- async active high reset
            if RESET = '1' then
                h_sync_cnt <= 0;
                v_sync_cnt <= 0;
            elsif rising_edge(CLK100MHZ) then
                if PIXEL_EN25MHZ = '1' then
                    -- increment or wrap horizontial sync counter when 25Mhz pixel pulse is high
                    -- wrap means scanning the next row
                    if h_sync_cnt < (H_SYNC_PULSE - 1) then
                        h_sync_cnt <= h_sync_cnt + 1;
                    -- next row
                    else
                        h_sync_cnt <= 0;
                        -- increment or wrap the vertical sync counter when the horizontal sync counter is wrapping
                        -- wrap means scanning the next display frame
                        if v_sync_cnt < (V_SYNC_PULSE - 1) then
                            v_sync_cnt <= v_sync_cnt + 1;
                        else
                            v_sync_cnt <= 0;
                        end if;
                    end if;
                end if;
            end if;
        end process hv_sync_cnt_p;


        -- HSYNC CSA
        -- = 0 when hsync_cnt is in [656,752),
        -- else = 1
        HSYNC <= '1' when not ((h_sync_cnt >= (H_DISPLAY_END + H_FRONT_PORCH)) and (h_sync_cnt <= (H_DISPLAY_END + H_FRONT_PORCH + H_SYNC_WIDTH - 1))) else '0';

        -- VSYNC CSA
        -- = 0 when v_sync_cnt is in [490,492),
        -- else = 1
        VSYNC <= '1' when not ((v_sync_cnt >= (V_DISPLAY_END + V_FRONT_PORCH)) and (v_sync_cnt <= (V_DISPLAY_END + V_FRONT_PORCH + V_SYNC_WIDTH - 1))) else '0';


        -- X_POS CSA (displayable index [0, 640) )
        -- = 640 when v_sync_cnt >= 640 (not in visible zone)
        -- = [0, 640) when v_sync_cnt < 640 (in visible zone)
        x_pos_p: process(h_sync_cnt)
        begin
            if (h_sync_cnt >= (H_DISPLAY_START)) and (h_sync_cnt <= (H_DISPLAY_END - 1)) then
                X_POS <= std_logic_vector(to_unsigned(h_sync_cnt, X_POS'length));
            else
                X_POS <= std_logic_vector(to_unsigned(H_DISPLAY_END, X_POS'length));
            end if;

        end process x_pos_p;

        -- Y_POS CSA (displayable index [0, 480) )
        -- = 480 when v_sync_cnt >= 480 (not in visible zone)
        -- = [0, 480) when v_sync_cnt < 480 (in visible zone)
        y_pos_p: process(v_sync_cnt)
        begin
            if (v_sync_cnt >= (V_DISPLAY_START)) and (v_sync_cnt <= (V_DISPLAY_END - 1)) then
                Y_POS <= std_logic_vector(to_unsigned(v_sync_cnt, Y_POS'length));
            else
                Y_POS <= std_logic_vector(to_unsigned(V_DISPLAY_END, Y_POS'length));
            end if;
        end process y_pos_p;

        -- combinational logic updating the horizontal display enable signal
        -- h_display_en = 1 indicates that H SYNC PULSE is in the displayable ranage
        h_display_enable_p: process(h_sync_cnt)
        begin
            if (h_sync_cnt >= (H_DISPLAY_START)) and (h_sync_cnt <= (H_DISPLAY_END - 1)) then
                h_display_en <= '1';
            else
                h_display_en <= '0';
            end if;
        end process h_display_enable_p;


        -- combinational logic updating the vertical display enable signal
        -- v_display_en = 1 indicates that V SYNC PULSE is in the displayable ranage
        v_display_enable_p: process(v_sync_cnt)
        begin
            if (v_sync_cnt >= (V_DISPLAY_START)) and (v_sync_cnt <= (V_DISPLAY_END - 1)) then
                v_display_en <= '1';
            else
                v_display_en <= '0';
            end if;
        end process v_display_enable_p;


        -- DIS_EN = 1 indicates that both HSYNC and VSYNC are in the visible timing range
        -- X_POS and Y_POS are valid coordinates
        -- 0 <= X_POS < 640
        -- 0 <= Y_POS < 480
        DIS_EN <= '1' when (h_display_en = '1' and v_display_en = '1') else '0';
end rtl;
