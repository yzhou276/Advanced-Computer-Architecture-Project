-- Generate the periodic enable used by the display scan.

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity pulse_generator_1khz is
    port (
        clk   : in  std_logic;  -- 100MHz input clk (internally from Nexys-4)
        reset : in  std_logic;  -- active high async reset
        pulse : out std_logic   -- 1KHz pulse, period = 1ms, duty cycle = 1/100000 %
    );
end entity;

architecture rtl of pulse_generator_1khz is
    signal count: integer range 0 to 99999 := 0;
begin

    -- 100MHz / 1KHz = 100000 clk periods
    up_counter: process (clk, reset)
    begin
        if reset = '1' then
            count <=  0;
        elsif rising_edge(clk) then
            if count = 99999 then
                count <= 0;
            else
                count <= count + 1;
            end if;
        end if;
    end process up_counter;

    pulse <= '1' when (count = 0) else '0'; -- pulse high for 10ns, period 1ms


end architecture rtl;
