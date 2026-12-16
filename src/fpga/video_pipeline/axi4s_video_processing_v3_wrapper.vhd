------------------------------------------------
-- file: axi4s_video_processing_v3_wrapper.vhd
--
-- Description:
--   VHDL-1993 wrapper for axi4s_video_processing_v3.
--   Use this wrapper as the Vivado BD-added RTL module.
--
-- Notes:
--   - Compile this wrapper as VHDL-1993/VHDL.
------------------------------------------------

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity axi4s_video_processing_v3_wrapper is
    generic (
        C_RGB888_PIXEL_DATA_WIDTH : natural := 24;
        C_DATA_WIDTH_PER_COLOR    : natural := 8;
        C_SEL_WIDTH               : natural := 2;
        C_LINE_LENGTH             : natural := 640;
        C_NUM_LINE                : natural := 480;

        -- Fixed BD-visible threshold width.
        -- Set to G_MAG_WIDTH from sobel_edge_detector_pkg.
        C_EDGE_THRESHOLD_WIDTH    : natural := 12
    );
    port (
        -- Clock and reset
        aclk                        : in  std_logic;
        reset                       : in  std_logic;

        -- Control
        src_sel                     : in  std_logic_vector(C_SEL_WIDTH-1 downto 0);
        edge_threshold              : in  std_logic_vector(C_EDGE_THRESHOLD_WIDTH-1 downto 0);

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
end axi4s_video_processing_v3_wrapper;


architecture rtl of axi4s_video_processing_v3_wrapper is
begin

    axi4s_video_processing_v3_inst : entity work.axi4s_video_processing_v3
        generic map (
            C_RGB888_PIXEL_DATA_WIDTH => C_RGB888_PIXEL_DATA_WIDTH,
            C_DATA_WIDTH_PER_COLOR    => C_DATA_WIDTH_PER_COLOR,
            C_SEL_WIDTH               => C_SEL_WIDTH,
            C_LINE_LENGTH             => C_LINE_LENGTH,
            C_NUM_LINE                => C_NUM_LINE
        )
        port map (
            aclk                        => aclk,
            reset                       => reset,

            src_sel                     => src_sel,
            edge_threshold              => edge_threshold,

            s_axis_rgb888_video_tdata   => s_axis_rgb888_video_tdata,
            s_axis_rgb888_video_tlast   => s_axis_rgb888_video_tlast,
            s_axis_rgb888_video_tvalid  => s_axis_rgb888_video_tvalid,
            s_axis_rgb888_video_tready  => s_axis_rgb888_video_tready,
            s_axis_rgb888_video_tuser   => s_axis_rgb888_video_tuser,
            s_axis_rgb888_video_tkeep   => s_axis_rgb888_video_tkeep,

            m_axis_rgb888_video_tdata   => m_axis_rgb888_video_tdata,
            m_axis_rgb888_video_tlast   => m_axis_rgb888_video_tlast,
            m_axis_rgb888_video_tvalid  => m_axis_rgb888_video_tvalid,
            m_axis_rgb888_video_tready  => m_axis_rgb888_video_tready,
            m_axis_rgb888_video_tuser   => m_axis_rgb888_video_tuser
        );

end rtl;
