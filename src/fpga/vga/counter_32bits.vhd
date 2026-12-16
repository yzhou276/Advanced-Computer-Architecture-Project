----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 06/29/2024 06:37:20 PM
-- Design Name:
-- Module Name: counter_32bits - Behavioral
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

entity counter_32bits is
    Port (
        --Clock
        CLK100MHZ   : in std_logic;

        --INC
        INC         : in std_logic;

        --RST
        RST         : in std_logic;

        --Counter
        COUNTER     : out std_logic_vector(31 downto 0)
    );
end counter_32bits;

architecture rtl of counter_32bits is
        signal counter_sig : unsigned(31 downto 0) := (others => '0');
begin
        COUNTER <= std_logic_vector(counter_sig);

        counter_process: process(CLK100MHZ, RST)
        begin
            if RST = '1' then
                counter_sig <= (others => '0');

            elsif rising_edge(CLK100MHZ) then
                if INC = '1' then
                    counter_sig <= counter_sig + 1;
                end if;
            end if;

        end process counter_process;

end rtl;
