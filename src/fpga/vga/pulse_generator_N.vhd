----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 06/29/2024 08:01:44 PM
-- Design Name:
-- Module Name: pulse_generator_N - rtl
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

entity pulse_generator_N is
    generic(
        Nperiod : integer := 100000
    );
    port(
        clk   : in  std_logic;  -- 100MHz input clk (internally from Nexys-4) (can be any external clocks)
        reset : in  std_logic;  -- active high async reset
        pulse : out std_logic   -- clk / Nperiod pulse, period = Nperiod/clk_frequency, duty cycle = 1/Nperiod %
    );
end pulse_generator_N;

architecture rtl of pulse_generator_N is
    signal count: integer range 0 to Nperiod - 1 := 0;
begin

    -- clk / Nperiod = pulse frequency
    up_counter: process (clk, reset)
    begin
        if reset = '1' then
            count <=  0;
        elsif rising_edge(clk) then
            if count = (Nperiod - 1) then
                count <= 0;
            else
                count <= count + 1;
            end if;
        end if;
    end process up_counter;

    pulse <= '1' when (count = (Nperiod - 1)) else '0'; -- pulse high for 1/clk, period Nperiod/clk_frequency


end rtl;
