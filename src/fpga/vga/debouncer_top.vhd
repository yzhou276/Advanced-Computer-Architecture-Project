----------------------------------------------------------------------------------
-- Company:
-- Engineer:
--
-- Create Date: 06/29/2024 06:37:20 PM
-- Design Name:
-- Module Name: debouncer_top - Behavioral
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

-- Uncomment the following library declaration if using
-- arithmetic functions with Signed or Unsigned values
--use IEEE.NUMERIC_STD.ALL;

-- Uncomment the following library declaration if instantiating
-- any Xilinx leaf cells in this code.
--library UNISIM;
--use UNISIM.VComponents.all;

entity debouncer_top is
    generic (
        -- Debouncer Threshold
        THRESHOLD   :   integer := 10000000
    );
    Port (
        -- 100MHz
        CLK100MHZ   :   in std_logic;

        -- Counter Increment Signal
        BTN_INC     :   in std_logic;

        -- Active High Reset Signal
        BTN_RST     :   in std_logic;

        --Seg7 Display Signals
        SEG7_CATH   : out STD_LOGIC_VECTOR (7 downto 0);
        AN          : out STD_LOGIC_VECTOR (7 downto 0)
    );
end debouncer_top;

architecture rtl of debouncer_top is
        -- 32bit counter
        component counter_32bits is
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
        end component counter_32bits;
        -- push button debouncer
        component button_debouncer is
            generic (
                -- Minimum consecutive high periods to acknowledge button press (default: 10,000,000)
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
        end component button_debouncer;
        -- seven segment controller
        component seg7_controller is
            port (
                clk   : in  std_logic;
                reset : in  std_logic;
                char0, char1, char2, char3, char4, char5, char6, char7: in std_logic_vector(3 downto 0);
                AN    : out std_logic_vector(7 downto 0);
                SEG7_CATH:  out std_logic_vector(7 downto 0)
            );
        end component seg7_controller;

        signal debounced_rst : std_logic;
        signal debounced_inc : std_logic;
        signal counter       : std_logic_vector(31 downto 0);
begin

        reset_debounce : button_debouncer
        generic map (
          THRESHOLD => THRESHOLD
        )
        port map (
          CLK100MHZ     => CLK100MHZ,
          BTN           => BTN_RST,
          BTN_PRESS     => debounced_rst
        );

        inc_debounce : button_debouncer
        generic map (
          THRESHOLD => THRESHOLD
        )
        port map (
          CLK100MHZ     => CLK100MHZ,
          BTN           => BTN_INC,
          BTN_PRESS     => debounced_inc
        );

        counter_32bits_inst: counter_32bits
        port map (
          CLK100MHZ => CLK100MHZ,
          INC       => debounced_inc,
          RST       => debounced_rst,
          COUNTER   => counter
        );

        seg7_controller_inst: seg7_controller
        port map (
          clk       => CLK100MHZ,
          reset     => debounced_rst,
          char0     => counter(3 downto 0),
          char1     => counter(7 downto 4),
          char2     => counter(11 downto 8),
          char3     => counter(15 downto 12),
          char4     => counter(19 downto 16),
          char5     => counter(23 downto 20),
          char6     => counter(27 downto 24),
          char7     => counter(31 downto 28),
          AN        => AN,
          SEG7_CATH => SEG7_CATH
        );

end rtl;
