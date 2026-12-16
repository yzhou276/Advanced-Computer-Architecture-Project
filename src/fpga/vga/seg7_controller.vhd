-- Select the digit value for the currently active display position.

library IEEE;
use IEEE.std_logic_1164.all;

entity seg7_controller is
    port (
        clk   : in  std_logic;
        reset : in  std_logic;
        char0, char1, char2, char3, char4, char5, char6, char7: in std_logic_vector(3 downto 0);
        AN    : out std_logic_vector(7 downto 0);
        SEG7_CATH:  out std_logic_vector(7 downto 0)
    );
end entity;

architecture rtl of seg7_controller is
    signal digit_display : std_logic_vector(3 downto 0);
    signal pulse_1khz    : std_logic;
    signal char_sel      : std_logic_vector(2 downto 0);

    -- pulse_generator_1khz declaration
    component pulse_generator_1khz is
        port (
            clk   : in  std_logic;  -- 100MHz input clk (internally from Nexys-4)
            reset : in  std_logic;  -- active high async reset
            pulse : out std_logic   -- 1KHz pulse, period = 1ms, duty cycle = 1/100000 %
        );
    end component;

    -- anode_controller declaration
    component anode_controller is
        port (
            clk         : in std_logic; -- 100MHz input clk (internally from Nexys-4)
            reset       : in std_logic; -- active high async reset
            pulse       : in std_logic; -- 1KHz pulse from the pulse generator illuminates next seg7 display
            AN          : out std_logic_vector(7 downto 0); -- select which 7-segment displays to turn on
            char_sel    : out std_logic_vector(2 downto 0)  -- select which input digits to display
        );
    end component;

    -- seg7_hex encoder declaration (from lab 1&2 )
    component seg7_hex is
        port (
            digit: in std_logic_vector(3 downto 0);
            seg7:  out std_logic_vector(7 downto 0)
        );
    end component;
begin

    -- pulse_generator inst
    -- the 1khz pulse output is forwarded into the anode controller
    pulse_generator_1khz_inst: pulse_generator_1khz
    port map (
      clk   => clk,
      reset => reset,
      pulse => pulse_1khz
    );

    -- anode_controller inst
    anode_controller_inst: anode_controller
    port map (
      clk      => clk,
      reset    => reset,
      pulse    => pulse_1khz,
      AN       => AN,
      char_sel => char_sel
    );

    -- display the corresponding input 4-bit binary number based on the anode controller's character selection signal
    with char_sel select
        digit_display <= char0 when "000",
            char1 when "001",
            char2 when "010",
            char3 when "011",
            char4 when "100",
            char5 when "101",
            char6 when "110",
            char7 when others;

    -- seg7_hex encoder inst
    -- convert the 4-bit binary value to the corresponding seven-segment display pattern (active low pattern)
    -- the output of the encoder "seg7" is routed to the seven-segment display cathode pins
    seg7_hex_inst: seg7_hex
    port map (
      digit => digit_display,
      seg7  => SEG7_CATH
    );

end architecture rtl;
