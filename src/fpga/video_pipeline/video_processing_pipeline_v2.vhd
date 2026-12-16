------------------------------------------------
-- file: video processing pipeline version 2
--
-- author: Yuchen Zhou
--
-- Description:
--
-- standard: VHDL
------------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity video_processing_pipeline_v2 is
    generic (
        C_RGB888_PIXEL_DATA_WIDTH   :   natural := 24;
        C_DATA_WIDTH_PER_COLOR      :   natural := 8;
        C_SEL_WIDTH                 :   natural := 2
    );
    port (
        -- clk
        aclk                        :   in  std_logic;
        -- reset (active-high)
        reset                       :   in  std_logic;

        -- video selection
        src_sel                     :   in  std_logic_vector(C_SEL_WIDTH-1 downto 0);

        -- axis4 video slave interface
        s_axis_rgb888_video_tdata   :   in  std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
        s_axis_rgb888_video_tlast   :   in  std_logic;
        s_axis_rgb888_video_tvalid  :   in  std_logic;
        s_axis_rgb888_video_tready  :   out std_logic;
        s_axis_rgb888_video_tuser   :   in  std_logic_vector(0 downto 0);
        s_axis_rgb888_video_tkeep   :   in  std_logic_vector(2 downto 0);   -- optional


        -- axis4 video master interface
        m_axis_rgb888_video_tdata   :   out std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
        m_axis_rgb888_video_tlast   :   out std_logic;
        m_axis_rgb888_video_tvalid  :   out std_logic;
        m_axis_rgb888_video_tready  :   in  std_logic;
        m_axis_rgb888_video_tuser   :   out std_logic_vector(0 downto 0)

    );
end entity video_processing_pipeline_v2;

architecture rtl of video_processing_pipeline_v2 is

    -- rgb888, grayscale, sobel
    constant C_NUM_VIDEO_SOURCE : natural := 3;
    -- width of switch selection width = ceil(log(# video source))
    constant C_SWITCH_SEL_WIDTH : natural := integer(ceil(log2(real(C_NUM_VIDEO_SOURCE))));

    -- axis enable
    signal axis_ce      : std_logic;

    signal m_tvalid_int : std_logic;

    -- grayscale path
    signal grayscale_rgb888_output_data : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
    signal grayscale_rgb888_output_vld  : std_logic;

    -- original path delayed to match grayscale 1-cycle latency
    signal origin_rgb888_data_r : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0) := (others => '0');
    signal origin_rgb888_vld_r  : std_logic := '0';
    signal origin_rgb888_user_r : std_logic_vector(0 downto 0) := (others => '0');
    signal origin_rgb888_last_r : std_logic := '0';
    signal origin_rgb888_keep_r : std_logic_vector(2 downto 0) := (others => '0');

    -- output sideband from switch
    signal switch_video_data : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
    signal switch_video_vld  : std_logic;
    signal switch_video_sof  : std_logic;

    signal m_tlast_r : std_logic := '0';

begin

    --------------------------------------------------------------------
    -- AXI4-Stream backpressure control
    --
    -- Accept a new input pixel only if:
    --   1. output is currently empty, or
    --   2. downstream accepts current output this cycle.
    --------------------------------------------------------------------
    axis_ce <= m_axis_rgb888_video_tready or not m_tvalid_int;

    s_axis_rgb888_video_tready <= axis_ce;

    --------------------------------------------------------------------
    -- Original path delay.
    -- This delay must match the grayscale module latency.
    --------------------------------------------------------------------
    process (aclk)
    begin
        if rising_edge(aclk) then
            if reset = '1' then
                origin_rgb888_data_r <= (others => '0');
                origin_rgb888_last_r <= '0';
                origin_rgb888_user_r <= (others => '0');
                origin_rgb888_vld_r  <= '0';
                origin_rgb888_keep_r <= (others => '0');

            elsif axis_ce = '1' then
                origin_rgb888_data_r <= s_axis_rgb888_video_tdata;
                origin_rgb888_last_r <= s_axis_rgb888_video_tlast;
                origin_rgb888_user_r <= s_axis_rgb888_video_tuser;
                origin_rgb888_vld_r  <= s_axis_rgb888_video_tvalid;
                origin_rgb888_keep_r <= s_axis_rgb888_video_tkeep;
            end if;
        end if;
    end process;

    --------------------------------------------------------------------
    -- Grayscale path.
    -- This module must only advance when axis_ce = '1'.
    --------------------------------------------------------------------
    rgb888_to_gray_rgb888_inst : entity work.rgb888_to_gray_rgb888
    port map (
        CLK                 => aclk,
        I_CE                => axis_ce,
        I_VLD               => s_axis_rgb888_video_tvalid,
        I_RGB888            => s_axis_rgb888_video_tdata,
        O_VLD               => grayscale_rgb888_output_vld,
        O_GRAYSCALE_RGB888  => grayscale_rgb888_output_data
    );

    --------------------------------------------------------------------
    -- Frame-locked source switch.
    --
    -- source 0 = original
    -- source 1 = grayscale
    --
    -- Packing:
    --   i_video_src[23:0]  = original
    --   i_video_src[47:24] = grayscale
    --------------------------------------------------------------------
    video_source_switch_inst : entity work.video_source_switch
    generic map (
        G_NUM_VIDEO_SOURCE        => C_NUM_VIDEO_SOURCE,
        G_SWITCH_SEL_WIDTH        => C_SWITCH_SEL_WIDTH,
        G_VIDEO_SOURCE_DATA_WIDTH => C_RGB888_PIXEL_DATA_WIDTH
    )
    port map (
        clk         => aclk,
        reset       => reset,
        i_ce        => axis_ce,

        i_sof       => origin_rgb888_user_r(0),
        i_video_src => grayscale_rgb888_output_data & origin_rgb888_data_r,
        i_video_vld => grayscale_rgb888_output_vld and origin_rgb888_vld_r,
        i_sel       => src_sel(C_SWITCH_SEL_WIDTH-1 downto 0),

        o_video_src => switch_video_data,
        o_video_vld => switch_video_vld,
        o_sof       => switch_video_sof
    );

    --------------------------------------------------------------------
    -- Delay TLAST to match switch output.
    -- video_source_switch registers output, so TLAST also needs one
    -- extra registered stage with the same axis_ce.
    --------------------------------------------------------------------
    process (aclk)
    begin
        if rising_edge(aclk) then
            if reset = '1' then
                m_tlast_r <= '0';
            elsif axis_ce = '1' then
                m_tlast_r <= origin_rgb888_last_r and origin_rgb888_vld_r;
            end if;
        end if;
    end process;

    --------------------------------------------------------------------
    -- AXIS master output
    --------------------------------------------------------------------
    m_axis_rgb888_video_tdata       <= switch_video_data;
    m_axis_rgb888_video_tvalid      <= switch_video_vld;
    m_axis_rgb888_video_tuser(0)    <= switch_video_sof;
    m_axis_rgb888_video_tlast       <= m_tlast_r;

    m_tvalid_int <= switch_video_vld;


end architecture rtl;
