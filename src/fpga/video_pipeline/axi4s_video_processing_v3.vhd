------------------------------------------------
-- file: axi4s_video_processing_v3.vhd
--
-- author: Yuchen Zhou
--
-- Description:
--   AXI4-Stream RGB888 video processing pipeline.
--
--   Source selection:
--     0 = original RGB888 aligned to Sobel timing
--     1 = grayscale RGB888 aligned to Sobel timing
--     2 = Sobel edge RGB888
--
--   src_sel is only accepted during spare/idle time, when the output
--   processing stream is not actively producing valid pixels.
--
-- standard: VHDL-2008
------------------------------------------------

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity axi4s_video_processing_v3 is
    generic (
        C_RGB888_PIXEL_DATA_WIDTH   : natural := 24;
        C_DATA_WIDTH_PER_COLOR      : natural := 8;
        C_SEL_WIDTH                 : natural := 2;

        C_LINE_LENGTH               : natural := 640;
        C_NUM_LINE                  : natural := 480
    );
    port (
        -- clk
        aclk                        : in  std_logic;

        -- reset, active-high
        reset                       : in  std_logic;

        -- video selection
        src_sel                     : in  std_logic_vector(C_SEL_WIDTH-1 downto 0);

        -- Sobel threshold
        edge_threshold              : in  std_logic_vector(G_MAG_WIDTH-1 downto 0);

        -- AXI4-Stream video slave interface
        s_axis_rgb888_video_tdata   : in  std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
        s_axis_rgb888_video_tlast   : in  std_logic;
        s_axis_rgb888_video_tvalid  : in  std_logic;
        s_axis_rgb888_video_tready  : out std_logic;
        s_axis_rgb888_video_tuser   : in  std_logic_vector(0 downto 0);
        s_axis_rgb888_video_tkeep   : in  std_logic_vector(2 downto 0);

        -- AXI4-Stream video master interface
        m_axis_rgb888_video_tdata   : out std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
        m_axis_rgb888_video_tlast   : out std_logic;
        m_axis_rgb888_video_tvalid  : out std_logic;
        m_axis_rgb888_video_tready  : in  std_logic;
        m_axis_rgb888_video_tuser   : out std_logic_vector(0 downto 0)
    );
end entity;


architecture rtl of axi4s_video_processing_v3 is

    --------------------------------------------------------------------
    -- Source indices
    --------------------------------------------------------------------
    constant C_SRC_ORIGINAL : unsigned(C_SEL_WIDTH-1 downto 0) := to_unsigned(0, C_SEL_WIDTH);
    constant C_SRC_GRAY     : unsigned(C_SEL_WIDTH-1 downto 0) := to_unsigned(1, C_SEL_WIDTH);
    constant C_SRC_SOBEL    : unsigned(C_SEL_WIDTH-1 downto 0) := to_unsigned(2, C_SEL_WIDTH);

    constant C_NUM_VIDEO_SOURCE : natural := 3;

    --------------------------------------------------------------------
    -- AXIS control
    --------------------------------------------------------------------
    signal axis_ce      : std_logic := '0';
    signal m_tvalid_int : std_logic := '0';

    --------------------------------------------------------------------
    -- Grayscale path
    --------------------------------------------------------------------
    signal grayscale_rgb888_output_data : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0) := (others => '0');
    signal grayscale_rgb888_output_vld  : std_logic := '0';

    --------------------------------------------------------------------
    -- Original path delayed to match grayscale 1-cycle latency
    --------------------------------------------------------------------
    signal origin_rgb888_data_r : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0) := (others => '0');
    signal origin_rgb888_vld_r  : std_logic := '0';
    signal origin_rgb888_user_r : std_logic_vector(0 downto 0) := (others => '0');
    signal origin_rgb888_last_r : std_logic := '0';
    signal origin_rgb888_keep_r : std_logic_vector(2 downto 0) := (others => '0');

    --------------------------------------------------------------------
    -- Sobel/alignment block outputs
    --------------------------------------------------------------------
    signal sobel_vld       : std_logic := '0';
    signal sobel_edge      : std_logic := '0';
    signal sobel_sof       : std_logic := '0';
    signal sobel_eol       : std_logic := '0';

    signal rgb_aligned     : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0) := (others => '0');
    signal gray_aligned    : std_logic_vector(C_DATA_WIDTH_PER_COLOR-1 downto 0) := (others => '0');

    signal gray_rgb888_aligned  : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0) := (others => '0');
    signal sobel_rgb888_aligned : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0) := (others => '0');

    --------------------------------------------------------------------
    -- Source select register
    --
    -- src_sel can change anytime, but active_sel_r only updates when the
    -- output processing stream is idle. This avoids switching mid-frame.
    --------------------------------------------------------------------
    signal active_sel_r : std_logic_vector(C_SEL_WIDTH-1 downto 0) := (others => '0');

begin

    --------------------------------------------------------------------
    -- AXI4-Stream backpressure control
    --
    -- The whole pipeline advances only when:
    --   1. downstream is ready, or
    --   2. current output register/stream is empty.
    --------------------------------------------------------------------
    axis_ce <= m_axis_rgb888_video_tready or not m_tvalid_int;

    s_axis_rgb888_video_tready <= axis_ce;

    --------------------------------------------------------------------
    -- Original path delay.
    --
    -- This delay matches the grayscale module latency.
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
    --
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
    -- Sobel/alignment block.
    --
    -- Inputs:
    --   - grayscale from grayscale pipeline
    --   - RGB from the matching 1-cycle original delay
    --
    -- Outputs:
    --   - rgb_aligned
    --   - gray_aligned
    --   - sobel_edge
    --
    -- These three outputs are aligned to the same pixel coordinate.
    --------------------------------------------------------------------
    sobel_frame_en_v2_inst : entity work.sobel_frame_en_v2
        generic map (
            C_LINE_LENGTH  => C_LINE_LENGTH,
            C_NUM_LINE     => C_NUM_LINE
        )
        port map (
            clk             => aclk,
            reset           => reset,
            en              => axis_ce,

            vld             => grayscale_rgb888_output_vld,
            grayscale       => grayscale_rgb888_output_data(C_DATA_WIDTH_PER_COLOR-1 downto 0),
            rgb             => origin_rgb888_data_r,
            sof             => origin_rgb888_user_r(0),
            eol             => origin_rgb888_last_r,

            edge_threshold  => edge_threshold,

            sobel_vld       => sobel_vld,
            sobel_edge      => sobel_edge,
            sobel_sof       => sobel_sof,
            sobel_eol       => sobel_eol,

            rgb_out         => rgb_aligned,
            grayscale_out   => gray_aligned
        );

    --------------------------------------------------------------------
    -- Build aligned RGB888 versions of each selectable output source.
    --------------------------------------------------------------------
    gray_rgb888_aligned <= gray_aligned & gray_aligned & gray_aligned;

    sobel_rgb888_aligned <= (others => '1') when sobel_edge = '1'
                            else (others => '0');

    --------------------------------------------------------------------
    -- Source select update.
    --
    -- Only accept src_sel during spare time.
    --
    -- Here, spare time means the aligned processing stream is not
    -- producing valid output pixels:
    --
    --   sobel_vld = '0'
    --
    -- Therefore, active_sel_r cannot change in the middle of a frame.
    --------------------------------------------------------------------
    process (aclk)
    begin
        if rising_edge(aclk) then
            if reset = '1' then
                active_sel_r <= (others => '0');

            elsif axis_ce = '1' then
                if sobel_vld = '0' then
                    if unsigned(src_sel) < C_NUM_VIDEO_SOURCE then
                        active_sel_r <= src_sel;
                    else
                        active_sel_r <= std_logic_vector(C_SRC_ORIGINAL);
                    end if;
                end if;
            end if;
        end if;
    end process;

    --------------------------------------------------------------------
    -- Final output mux.
    --
    -- All selectable sources are already aligned.
    --------------------------------------------------------------------
    process (all)
    begin
        m_axis_rgb888_video_tdata <= rgb_aligned;

        case unsigned(active_sel_r) is

            when C_SRC_ORIGINAL =>
                m_axis_rgb888_video_tdata <= rgb_aligned;

            when C_SRC_GRAY =>
                m_axis_rgb888_video_tdata <= gray_rgb888_aligned;

            when C_SRC_SOBEL =>
                m_axis_rgb888_video_tdata <= sobel_rgb888_aligned;

            when others =>
                m_axis_rgb888_video_tdata <= rgb_aligned;

        end case;
    end process;

    --------------------------------------------------------------------
    -- AXIS output timing.
    --
    -- Timing comes from sobel_frame_en_v2 because that block defines the
    -- aligned frame stream.
    --------------------------------------------------------------------
    m_tvalid_int               <= sobel_vld;

    m_axis_rgb888_video_tvalid <= m_tvalid_int;
    m_axis_rgb888_video_tlast  <= sobel_eol;
    m_axis_rgb888_video_tuser  <= (0 => sobel_sof);

end architecture rtl;
