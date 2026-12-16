-- Connect the VGA lab display controls to the board inputs.

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.numeric_std.all;
use work.vga_640_480_pkg.all;

entity lab_5_6_top is
    port (
        ---- INPUT
        -- Global Clock
        CLK100MHZ       :   in  std_logic;
        -- reset
        RESET           :   in  std_logic;
        -- BUTTONS -- need debouce
        BTN_U           :   in  std_logic;
        BTN_D           :   in  std_logic;
        BTN_L           :   in  std_logic;
        BTN_R           :   in  std_logic;

        ---- OUTPUT
        -- VGA Horizontal Sync Signal
        HSYNC           :   out std_logic;
        -- VSYNC
        VSYNC           :   out std_logic;
        -- VGA_RED
        VGA_RED         :   out std_logic_vector(3 downto 0);
        -- VGA_GREEN
        VGA_GREEN       :   out std_logic_vector(3 downto 0);
        -- VGA_BLUE
        VGA_BLUE        :   out std_logic_vector(3 downto 0)
        --Seg7 Display Signals
        --SEG7_CATH       :   out STD_LOGIC_VECTOR (7 downto 0);
        --AN              :   out STD_LOGIC_VECTOR (7 downto 0)
    );
end entity lab_5_6_top;

architecture rtl of lab_5_6_top is

    -- Pulse Generator
    component pulse_generator_N is
        generic(
            Nperiod : integer := 100000
        );
        port(
            clk   : in  std_logic;  -- 100MHz input clk (internally from Nexys-4) (can be any external clocks)
            reset : in  std_logic;  -- active high async reset
            pulse : out std_logic   -- clk / Nperiod pulse, period = Nperiod/clk_frequency, duty cycle = 1/Nperiod %
        );
    end component pulse_generator_N;

    -- VGA Timing Control
    component vga_time_control_640_480_60fps is
        port
        (
            ---- INPUT
            -- Global Clock
            CLK100MHZ       :   in  std_logic;
            -- Pixel Enable Pulse
            PIXEL_EN25MHZ   :   in  std_logic;
            -- reset
            RESET           :   in  std_logic;

            ---- OUTPUT
            -- HSYNC
            HSYNC           :   out std_logic;
            -- VSYNC
            VSYNC           :   out std_logic;
            -- Display_en : indicate the pixels are visible
            DIS_EN          :   out std_logic;
            -- Pixel X_pos
            X_POS           :   out std_logic_vector(9 downto 0);
            -- Pixel Y_pos
            Y_POS           :   out std_logic_vector(8 downto 0)

        );
    end component vga_time_control_640_480_60fps;

    -- VGA Video Control - Checkerboard
    component vga_display_checkerboard_640_480_60fps is
        generic(
            H_DISPLAY_PIXEL :   integer := 640;
            V_DISPLAY_PIXEL :   integer := 480;
            X_START         :   integer := 0;
            Y_START         :   integer := 0;
            X_MAX           :   integer := 20;
            Y_MAX           :   integer := 15
        );
        port (
            ---- INPUT
            -- Global Clock
            CLK100MHZ       :   in  std_logic;
            -- reset
            RESET           :   in  std_logic;

            DIS_EN          :   in  std_logic;
            X_POS           :   in  std_logic_vector(9 downto 0);
            Y_POS           :   in  std_logic_vector(8 downto 0);
            -- move the red square
            MOVE_UP         :   in  std_logic;
            MOVE_DOWN       :   in  std_logic;
            MOVE_LEFT       :   in  std_logic;
            MOVE_RIGHT      :   in  std_logic;

            ---- OUTPUT
            VGA_RED         :   out std_logic_vector(3 downto 0);
            VGA_GREEN       :   out std_logic_vector(3 downto 0);
            VGA_BLUE        :   out std_logic_vector(3 downto 0);

            RED_X           :   out std_logic_vector(7 downto 0);
            RED_Y           :   out std_logic_vector(7 downto 0)

        );
    end component vga_display_checkerboard_640_480_60fps;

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
    -- component seg7_controller is
    --     port (
    --         clk   : in  std_logic;
    --         reset : in  std_logic;
    --         char0, char1, char2, char3, char4, char5, char6, char7: in std_logic_vector(3 downto 0);
    --         AN    : out std_logic_vector(7 downto 0);
    --         SEG7_CATH:  out std_logic_vector(7 downto 0)
    --     );
    -- end component seg7_controller;

    signal PIXEL_EN25MHZ    :   std_logic;
    signal DIS_EN           :   std_logic;
    signal X_POS            :   std_logic_vector(9 downto 0);
    signal Y_POS            :   std_logic_vector(8 downto 0);
    signal RED_X            :   std_logic_vector(7 downto 0);
    signal RED_Y            :   std_logic_vector(7 downto 0);
    signal DEBOUCED_UP      :   std_logic;
    signal DEBOUCED_DOWN    :   std_logic;
    signal DEBOUCED_LEFT    :   std_logic;
    signal DEBOUCED_RIGHT   :   std_logic;
begin

    -- PIXEL strobe generator (Since we need the 25MHz pixel strobe pulse, we output one pulse every 4 periods using the 100MHz clock)
    PULSE_25MHZ: pulse_generator_N
    generic map (
      Nperiod => 4
    )
    port map (
      clk   => CLK100MHZ,
      reset => RESET,
      pulse => PIXEL_EN25MHZ
    );

    -- VGA 640 x 480 60FPS Time Synchronizer
    vga_time_control_640_480_60fps_inst: vga_time_control_640_480_60fps
    port map (
      CLK100MHZ     => CLK100MHZ,
      PIXEL_EN25MHZ => PIXEL_EN25MHZ,
      RESET         => RESET,
      HSYNC         => HSYNC,
      VSYNC         => VSYNC,
      DIS_EN        => DIS_EN,
      X_POS         => X_POS,
      Y_POS         => Y_POS
    );

    -- deboucing all four push buttons
    debouce_up_inst: button_debouncer
    generic map (
      THRESHOLD => 10000000
    )
    port map (
      CLK100MHZ     => CLK100MHZ,
      BTN           => BTN_U,
      BTN_PRESS     => DEBOUCED_UP
    );

    debouce_down_inst: button_debouncer
    generic map (
      THRESHOLD => 10000000
    )
    port map (
      CLK100MHZ     => CLK100MHZ,
      BTN           => BTN_D,
      BTN_PRESS     => DEBOUCED_DOWN
    );

    debouce_left_inst: button_debouncer
    generic map (
      THRESHOLD => 10000000
    )
    port map (
      CLK100MHZ     => CLK100MHZ,
      BTN           => BTN_L,
      BTN_PRESS     => DEBOUCED_LEFT
    );

    debouce_right_inst: button_debouncer
    generic map (
      THRESHOLD => 10000000
    )
    port map (
      CLK100MHZ     => CLK100MHZ,
      BTN           => BTN_R,
      BTN_PRESS     => DEBOUCED_RIGHT
    );

    -- control the VGA RBG values for the visible area of a frame based on inputs (checkerboard for this lab)
    -- this video controls module can replaceable based on mission requirements
    checker_inst: vga_display_checkerboard_640_480_60fps
    generic map (
      H_DISPLAY_PIXEL => H_DISPLAY_PIXEL,
      V_DISPLAY_PIXEL => V_DISPLAY_PIXEL,
      X_START         => 0,
      Y_START         => 0,
      X_MAX           => 20,
      Y_MAX           => 15
    )
    port map (
      CLK100MHZ     => CLK100MHZ,
      RESET         => RESET,
      DIS_EN        => DIS_EN,
      X_POS         => X_POS,
      Y_POS         => Y_POS,
      VGA_RED       => VGA_RED,
      VGA_GREEN     => VGA_GREEN,
      VGA_BLUE      => VGA_BLUE,
      MOVE_UP       => DEBOUCED_UP,
      MOVE_DOWN     => DEBOUCED_DOWN,
      MOVE_LEFT     => DEBOUCED_LEFT,
      MOVE_RIGHT    => DEBOUCED_RIGHT,
      RED_X         => open,
      RED_Y         => open
    );

    -- -- display the red square coordinate on the 7-seg display using the bottom four modules and display '0' on the top four modules
    -- seg7_controller_inst: seg7_controller
    -- port map (
    --   clk       => CLK100MHZ,
    --   reset     => RESET,
    --   char0     => RED_Y(3 downto 0),
    --   char1     => RED_Y(7 downto 4),
    --   char2     => RED_X(3 downto 0),
    --   char3     => RED_X(7 downto 4),
    --   char4     => (others => '0'),
    --   char5     => (others => '0'),
    --   char6     => (others => '0'),
    --   char7     => (others => '0'),
    --   AN        => AN,
    --   SEG7_CATH => SEG7_CATH
    -- );

end architecture rtl;
