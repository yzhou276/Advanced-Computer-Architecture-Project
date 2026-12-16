-----------------------------------------------
-- file: rgb888_to_gray_rgb888_v2.vhd
--
-- author: Yuchen Zhou
--
-- description: convert rgb888 pixel into grayscale
--              output the grayscale using rgb888
--
-- standard: VHDL-2008
--
-- modification:
--      * forwarding
--
-----------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity rgb888_to_gray_rgb888_v2 is
    generic (
        C_RGB888_PIXEL_DATA_WIDTH : natural := 24;
        C_DATA_WIDTH_PER_COLOR    : natural := C_RGB888_PIXEL_DATA_WIDTH/3
    );
    port (
        CLK                 : in    std_logic;

        I_VLD               : in    std_logic;
        I_CE                : in    std_logic;
        -- R - [C_RGB888_PIXEL_DATA_WIDTH - 1 to C_RGB888_PIXEL_DATA_WIDTH - 8]     = [23:16]
        -- G - [C_RGB888_PIXEL_DATA_WIDTH - 9 to C_RGB888_PIXEL_DATA_WIDTH - 16]    = [15:8]
        -- B - [C_RGB888_PIXEL_DATA_WIDTH - 17 to C_RGB888_PIXEL_DATA_WIDTH - 24]   = [7:0]
        I_RGB888            : in    std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);

        O_VLD               : out   std_logic := '0';
        O_GRAYSCALE_RGB888  : out   std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0) := (others => '0')
    );
end entity;

architecture rtl of rgb888_to_gray_rgb888_v2 is


    signal gray8    :   unsigned(C_DATA_WIDTH_PER_COLOR-1 downto 0);

    --- For the grayscale value Y, Y = 0.299R + 0.587G + 0.114B in decimal unit
    --- In fixed-point
    --- Y ~ (77R+150G+29B)/256
    function rgb888_to_grayscale_convert (
        rgb888: std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0)
    )
    return std_logic_vector is
        variable red    : unsigned(C_DATA_WIDTH_PER_COLOR-1 downto 0);
        variable green  : unsigned(C_DATA_WIDTH_PER_COLOR-1 downto 0);
        variable blue   : unsigned(C_DATA_WIDTH_PER_COLOR-1 downto 0);
        variable sum    : unsigned(2*C_DATA_WIDTH_PER_COLOR-1 downto 0);
    begin
        red     := unsigned(rgb888(C_DATA_WIDTH_PER_COLOR*3-1 downto C_DATA_WIDTH_PER_COLOR*2));
        green   := unsigned(rgb888(C_DATA_WIDTH_PER_COLOR*2-1 downto C_DATA_WIDTH_PER_COLOR*1));
        blue    := unsigned(rgb888(C_DATA_WIDTH_PER_COLOR*1-1 downto C_DATA_WIDTH_PER_COLOR*0));

        -- The maximum 8-bit sum is 65,280 and fits in 16 bits.
        sum     := resize(red * 77,     2*C_DATA_WIDTH_PER_COLOR) +
                   resize(green * 150,  2*C_DATA_WIDTH_PER_COLOR) +
                   resize(blue * 29,    2*C_DATA_WIDTH_PER_COLOR);

        -- divide by 256 (sliding the sum variable)
        return std_logic_vector(sum(2*C_DATA_WIDTH_PER_COLOR-1 downto C_DATA_WIDTH_PER_COLOR));

    end function rgb888_to_grayscale_convert;

begin

    process (CLK)
        variable grayscale  :   std_logic_vector(C_DATA_WIDTH_PER_COLOR-1 downto 0);
    begin
        if rising_edge(CLK) then
            if I_CE = '1' then
                O_VLD <= I_VLD;

                if I_VLD = '1' then
                    grayscale          := rgb888_to_grayscale_convert(I_RGB888);
                    -- grayscale calculation here
                    O_GRAYSCALE_RGB888 <= grayscale & grayscale & grayscale;
                else
                    O_GRAYSCALE_RGB888 <= (others => '0');
                end if;
            end if;
        end if;
    end process;

end architecture rtl;
