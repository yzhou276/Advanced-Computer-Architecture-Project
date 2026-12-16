-- Scan the seven-segment digits and drive their active-low enables.

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity anode_controller is
    port (
        clk         : in std_logic; -- 100MHz input clk (internally from Nexys-4)
        reset       : in std_logic; -- active high async reset
        pulse       : in std_logic; -- 1KHz pulse from the pulse generator illuminates next seg7 display
        AN          : out std_logic_vector(7 downto 0); -- select which 7-segment displays to turn on
        char_sel    : out std_logic_vector(2 downto 0)  -- select which input digits to display
    );
end entity;

architecture rtl of anode_controller is
    signal count : integer range 0 to 7 := 0;  -- counter that drives the anode controller, update the 7-segement display and digit to show at 1KHz frequency

begin

    -- increment the anode_controller counter using async_reset, clk, and pulse signal
    -- reset the count when the asynchronous reset is asserted
    -- increment the count when pulse is asserted on clk's rising edge
    -- need to manually set "count" to 0 after it reaches 7 since it is defined as an "integer" type. We need to manually implement the wrap-around behavior
    up_counter: process (clk, reset)
    begin
        if reset = '1' then
            count <=  0;
        elsif rising_edge(clk) then
            if pulse = '1' then
                if count = 7 then
                    count <= 0;
                else
                    count <= count + 1;
                end if;
            end if;
        end if;
    end process up_counter;

    -- anode select control
    with count select
        AN  <=  "11111110"  when 0,
                "11111101"  when 1,
                "11111011"  when 2,
                "11110111"  when 3,
                "11101111"  when 4,
                "11011111"  when 5,
                "10111111"  when 6,
                "01111111"  when others;

    -- digit select control
    char_sel  <= std_logic_vector(to_unsigned(count, char_sel'length));

end architecture;
