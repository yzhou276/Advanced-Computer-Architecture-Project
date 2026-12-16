----------------------------------------------------------------------------------
-- Company:
-- Engineer: Yuchen Zhou
--
-- Create Date: 06/29/2024 12:28:16 PM
-- Design Name:
-- Module Name: button_debouncer - rtl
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

entity button_debouncer is
    generic (
        -- Minimum consecutive high periods to acknowledge a button press (default: 10,000,000)
        THRESHOLD : integer := 10000000
    );
    Port (
        --Clock
        CLK100MHZ : in std_logic;
        -- Push Button
        BTN : in std_logic;
        -- Debouncer Output
        BTN_PRESS : out std_logic
    );
end button_debouncer;

architecture rtl of button_debouncer is
    -- increment when BTN is high
    signal counter      : integer range 0 to THRESHOLD := 0;
    -- ack_q_1 && ack_q_2 are for rising edge detection
    signal ack_q_1      : std_logic := '0';
    signal ack_q_2      : std_logic := '0';

begin

    -- we consider a "REAL" button press when the holding duration is longer than (THRESHOLD * clock period)
    -- only one period of button press signal will be issued in the course of one press-release
    -- Regardless of how long the user holds the button, it will be considered single press until the release
    button_counter: process (CLK100MHZ)
    begin
        if rising_edge(CLK100MHZ) then
            -- update ack_q_1
            if BTN = '1' then
                if counter < THRESHOLD then
                    counter <=  counter + 1;
                else
                    ack_q_1 <=  '1';
                end if;
            else
                ack_q_1 <=  '0';
                counter <=  0;
            end if;

            -- forward ack_q_1 to ack_q_2
            ack_q_2 <= ack_q_1;
        end if;

    end process button_counter;

    ----  debouncer rising edge detect
    -- a rising edge is the instant when the state of a signal is transitioned from 0 to 1
    -- we use two D FFs to implement the rising edge detector, one for previous state (ack_q_2) and one for current
    -- state (ack_q_1).
    -- a rising edge is occured when ack_q_2 == 0 and ack_q_1 == 1
    BTN_PRESS <= (not ack_q_2) and (ack_q_1);
end rtl;
