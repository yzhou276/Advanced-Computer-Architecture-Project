-- Decode a hexadecimal digit for the seven-segment display.

library IEEE;
use IEEE.std_logic_1164.all;

entity seg7_hex is
    port (
        digit: in std_logic_vector(3 downto 0);
        seg7:  out std_logic_vector(7 downto 0)
    );
end entity seg7_hex;

architecture rtl of seg7_hex is
begin

    -- seg7 = [DP, CG, CF, CE, CD, CC, CB, CA]
    digit_to_seven_seg_decode: process (digit)
    begin
        case digit is
            when x"0" =>
                seg7  <= "11000000";
            when x"1" =>
                seg7  <= "11111001";
            when x"2" =>
                seg7  <= "10100100";
            when x"3" =>
                seg7  <= "10110000";
            when x"4" =>
                seg7  <= "10011001";
            when x"5" =>
                seg7  <= "10010010";
            when x"6" =>
                seg7  <= "10000010";
            when x"7" =>
                seg7  <= "11111000";
            when x"8" =>
                seg7  <= "10000000";
            when x"9" =>
                seg7  <= "10010000";
            when x"A" =>
                seg7  <= "10001000";
            when x"B" =>
                seg7  <= "10000011";
            when x"C" =>
                seg7  <= "11000110";
            when x"D" =>
                seg7  <= "10100001";
            when x"E" =>
                seg7  <= "10000110";
            when others => --  == x'F' case
                seg7  <= "10001110";
        end case;

    end process;
end architecture rtl;
