-- rgb888_to_rgb444 converter

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

entity rgb888_to_rgb444 is
    port (
        I_RGB888        : in    std_logic_vector(23 downto 0);
        I_VLD           : in    std_logic;
        -- VGA_RED
        VGA_RED         : out   std_logic_vector(3 downto 0);
        -- VGA_GREEN
        VGA_GREEN       : out   std_logic_vector(3 downto 0);
        -- VGA_BLUE
        VGA_BLUE        : out   std_logic_vector(3 downto 0)

    );
end entity;

architecture rtl of rgb888_to_rgb444 is

begin

      VGA_RED   <= I_RGB888(23 downto 20) when I_VLD = '1' else (others => '0');
      VGA_GREEN <= I_RGB888(15 downto 12) when I_VLD = '1' else (others => '0');
      VGA_BLUE  <= I_RGB888(7 downto 4)   when I_VLD = '1' else (others => '0');


end architecture;
