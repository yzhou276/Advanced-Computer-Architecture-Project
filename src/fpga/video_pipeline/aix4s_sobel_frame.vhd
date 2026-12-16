------------------------------------------------------------
-- file: axi4s_sobel_frame
--
-- Author: Yuchen Zhou
--
-- Description:
--   AXI4-Stream wrapper around sobel_frame.
--   Input is grayscale RGB888 video.
--   Output is RGB888 binary Sobel edge video.
--
-- Standard: VHDL
------------------------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity aix4s_sobel_frame is
    generic (
        C_RGB888_PIXEL_DATA_WIDTH : natural := 24;
        C_DATA_WIDTH_PER_COLOR    : natural := 8;
        C_LINE_LENGTH             : integer := 640;
        C_NUM_LINE                : integer := 480
    );
    port (
        -- Clock
        aclk                        : in  std_logic;
        -- Active-high reset
        reset                       : in  std_logic;

        --------------------------------------------------------------------
        -- AXI4-Stream grayscale video slave interface
        --------------------------------------------------------------------
        s_axis_gray_video_tdata     : in  std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
        s_axis_gray_video_tlast     : in  std_logic;
        s_axis_gray_video_tvalid    : in  std_logic;
        s_axis_gray_video_tready    : out std_logic;
        s_axis_gray_video_tuser     : in  std_logic_vector(0 downto 0);
        s_axis_gray_video_tkeep     : in  std_logic_vector((C_RGB888_PIXEL_DATA_WIDTH/C_DATA_WIDTH_PER_COLOR)-1 downto 0);

        --------------------------------------------------------------------
        -- AXI4-Stream Sobel video master interface
        --------------------------------------------------------------------
        m_axis_sobel_video_tdata    : out std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
        m_axis_sobel_video_tlast    : out std_logic;
        m_axis_sobel_video_tvalid   : out std_logic;
        m_axis_sobel_video_tready   : in  std_logic;
        m_axis_sobel_video_tuser    : out std_logic_vector(0 downto 0);
        m_axis_sobel_video_tkeep    : out std_logic_vector((C_RGB888_PIXEL_DATA_WIDTH/C_DATA_WIDTH_PER_COLOR)-1 downto 0);

        --------------------------------------------------------------------
        -- Sobel threshold
        --------------------------------------------------------------------
        edge_threshold              : in  std_logic_vector(G_MAG_WIDTH - 1 downto 0)

    );
end entity;

architecture rtl of aix4s_sobel_frame is

    -- Input grayscale pixel extracted from RGB888.
    signal gray_pixel      : std_logic_vector(G_PIXEL_WIDTH-1 downto 0);



begin



end architecture rtl;
