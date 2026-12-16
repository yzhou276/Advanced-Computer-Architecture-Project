------------------------------------------------------------
-- file: sobel_edge_detector_en
--
-- Author: Yuchen Zhou
--
-- Description:
--   Top-level Sobel edge detector.
--   Builds a 3x3 sliding window, computes Sobel magnitude,
--   and compares the magnitude against a programmable threshold.
--
-- Standard: VHDL-2008
------------------------------------------------------------

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity sobel_edge_detector_en is
    generic (
        constant C_LINE_LENGTH  : integer := 640;
        constant C_NUM_LINE     : integer := 480
    );
    port (
        clk             : in  std_logic;
        reset           : in  std_logic;
        en              : in  std_logic;

        -- Input grayscale pixel stream
        vld             : in  std_logic;
        data            : in  std_logic_vector(G_PIXEL_WIDTH - 1 downto 0);
        sof             : in  std_logic;                                      -- start of frame
        eol             : in  std_logic;                                      -- end of line

        -- Sobel threshold in full magnitude width
        edge_threshold  : in  std_logic_vector(G_MAG_WIDTH - 1 downto 0);

        -- Output binary edge stream
        vld_out         : out std_logic;                                      -- output valid
        is_edge         : out std_logic                                       -- valid when vld_out = '1'
    );
end entity sobel_edge_detector_en;

architecture rtl of sobel_edge_detector_en is

    -- 3x3 sliding window generated from the input pixel stream
    signal sliding_window : sobel_window_t;
    signal vld_window     : std_logic;

    -- Sobel magnitude output from the convolution block
    signal vld_mag        : std_logic;
    signal sobel_mag      : std_logic_vector(G_MAG_WIDTH - 1 downto 0) := (others => '0');

begin

    --------------------------------------------------------------------------
    -- Window buffer
    --
    -- Converts the raster-order grayscale pixel stream into a valid 3x3
    -- sliding window. vld_window asserts when sliding_window is valid.
    --------------------------------------------------------------------------
    window_buffer_inst : entity work.window_buffer_en
        generic map (
            G_DATA_WIDTH  => G_PIXEL_WIDTH,
            G_LINE_LENGTH => C_LINE_LENGTH,
            G_NUM_LINE    => C_NUM_LINE
        )
        port map (
            clk     => clk,
            reset   => reset,
            en      => en,

            vld     => vld,
            data    => data,
            sof     => sof,
            eol     => eol,

            vld_out => vld_window,
            window  => sliding_window
        );


    --------------------------------------------------------------------------
    -- Sobel 3x3 convolution
    --
    -- Computes full-width Sobel magnitude:
    --   sobel_mag = abs(Gx) + abs(Gy)
    --------------------------------------------------------------------------
    sobel_3x3_conv_inst : entity work.sobel_3x3_conv_en
        port map (
            clk       => clk,
            reset     => reset,
            en        => en,

            i_vld     => vld_window,
            slide_win => sliding_window,

            o_vld     => vld_mag,
            o_mag     => sobel_mag
        );


    --------------------------------------------------------------------------
    -- Threshold comparison
    --
    -- Registers the binary edge result.
    -- is_edge is meaningful only when vld_out = '1'.
    --
    -- Adds one clock cycle of latency after vld_mag/sobel_mag.
    --------------------------------------------------------------------------
    threshold_proc : process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                vld_out <= '0';
                is_edge <= '0';

            elsif en = '1' then
                -- Pass valid through the threshold stage
                vld_out <= vld_mag;

                -- Default to no edge
                is_edge <= '0';

                -- Edge decision
                if vld_mag = '1' then
                    if unsigned(sobel_mag) > unsigned(edge_threshold) then
                        is_edge <= '1';
                    else
                        is_edge <= '0';
                    end if;
                end if;
            end if;
        end if;
    end process threshold_proc;

end architecture rtl;
