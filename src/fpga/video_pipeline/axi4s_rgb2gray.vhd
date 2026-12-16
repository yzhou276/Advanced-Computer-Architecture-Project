---------------------------------------------------
-- file: axi4s_rgb2gray.vhd
--
-- author: Yuchen Zhou
--
-- Description:
--
-- standard: VHDL
---------------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

entity axi4s_rgb2gray is
    generic (
        C_RGB888_PIXEL_DATA_WIDTH   :   natural := 24;
        C_DATA_WIDTH_PER_COLOR      :   natural := 8
    );
    port (
        -- clk
        aclk                            :   in  std_logic;
        -- reset (active-high)
        reset                           :   in  std_logic;

        -- axis4 video slave interface
        s_axis_rgb_video_tdata          :   in  std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
        s_axis_rgb_video_tlast          :   in  std_logic;
        s_axis_rgb_video_tvalid         :   in  std_logic;
        s_axis_rgb_video_tready         :   out std_logic;
        s_axis_rgb_video_tuser          :   in  std_logic_vector(0 downto 0);
        s_axis_rgb_video_tkeep          :   in  std_logic_vector((C_RGB888_PIXEL_DATA_WIDTH/C_DATA_WIDTH_PER_COLOR)-1 downto 0);


        -- axis4 video master interface (grayscale)
        m_axis_grayscale_video_tdata    :   out std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
        m_axis_grayscale_video_tlast    :   out std_logic;
        m_axis_grayscale_video_tvalid   :   out std_logic;
        m_axis_grayscale_video_tready   :   in  std_logic;
        m_axis_grayscale_video_tuser    :   out std_logic_vector(0 downto 0);
        m_axis_grayscale_video_tkeep    :   out std_logic_vector((C_RGB888_PIXEL_DATA_WIDTH/C_DATA_WIDTH_PER_COLOR)-1 downto 0)

    );
end entity axi4s_rgb2gray;

architecture rtl of axi4s_rgb2gray is

    -- axis enable
    signal axis_ce                      : std_logic;
    signal m_tvalid_int                 : std_logic;

    -- grayscale path
    signal grayscale_rgb888_output_data : std_logic_vector(C_RGB888_PIXEL_DATA_WIDTH-1 downto 0);
    signal grayscale_rgb888_output_vld  : std_logic;

begin

    --------------------------------------------------------------------
    -- AXI4-Stream backpressure control
    --
    -- Accept a new input pixel only if:
    --   1. output is currently empty, or
    --   2. downstream accepts current output this cycle.
    --------------------------------------------------------------------
    m_tvalid_int            <=  grayscale_rgb888_output_vld;
    axis_ce                 <=  m_axis_grayscale_video_tready or not m_tvalid_int;
    s_axis_rgb_video_tready <=  axis_ce;   -- accept input when the output stage can advance

    --------------------------------------------------------------------
    -- Grayscale path.
    -- This module must only advance when axis_ce = '1'.
    --------------------------------------------------------------------
    rgb888_to_gray_rgb888_inst : entity work.rgb888_to_gray_rgb888
    port map (
        CLK                 => aclk,
        I_CE                => axis_ce,
        I_VLD               => s_axis_rgb_video_tvalid,
        I_RGB888            => s_axis_rgb_video_tdata,
        O_VLD               => grayscale_rgb888_output_vld,
        O_GRAYSCALE_RGB888  => grayscale_rgb888_output_data
    );

    -- rgb888 to grayscale latency = 1
    process (aclk)
    begin
        if rising_edge(aclk) then
            if reset = '1' then
                m_axis_grayscale_video_tuser    <= (others => '0');
                m_axis_grayscale_video_tlast    <= '0';
                m_axis_grayscale_video_tkeep    <= (others => '0');
            elsif axis_ce = '1' then
                m_axis_grayscale_video_tuser    <= s_axis_rgb_video_tuser;
                m_axis_grayscale_video_tlast    <= s_axis_rgb_video_tlast;
                m_axis_grayscale_video_tkeep    <= s_axis_rgb_video_tkeep;
            end if;
        end if;
    end process;

    m_axis_grayscale_video_tdata    <=  grayscale_rgb888_output_data;
    m_axis_grayscale_video_tvalid   <=  grayscale_rgb888_output_vld;

end architecture rtl;
