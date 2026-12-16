------------------------------------------------
-- file: video_source_switch_v2.vhd
--
-- author: Yuchen Zhou
--
-- Description:
--   Frame-locked video source switch.
--   i_sel is sampled at SOF and held for the full frame.
--
-- standard: VHDL-2008
------------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

entity video_source_switch_v2 is
    generic (
        G_NUM_VIDEO_SOURCE        : integer := 2;
        G_SWITCH_SEL_WIDTH        : integer := 1;
        G_VIDEO_SOURCE_DATA_WIDTH : integer := 24
    );
    port (
        clk         : in  std_logic;
        reset       : in  std_logic;
        i_ce        : in  std_logic;

        i_sof       : in  std_logic;
        i_video_src : in  std_logic_vector(G_VIDEO_SOURCE_DATA_WIDTH*G_NUM_VIDEO_SOURCE-1 downto 0);
        i_video_vld : in  std_logic;
        i_sel       : in  std_logic_vector(G_SWITCH_SEL_WIDTH-1 downto 0);

        o_video_src : out std_logic_vector(G_VIDEO_SOURCE_DATA_WIDTH-1 downto 0);
        o_video_vld : out std_logic;
        o_sof       : out std_logic
    );
end entity;

architecture rtl of video_source_switch_v2 is

    constant C_SEL_WIDTH : integer := integer(ceil(log2(real(G_NUM_VIDEO_SOURCE))));

    signal sel_r : std_logic_vector(C_SEL_WIDTH-1 downto 0) := (others => '0');

begin

    process (clk)
        variable sel_next : std_logic_vector(C_SEL_WIDTH-1 downto 0);
        variable sel_idx  : integer;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                sel_r       <= (others => '0');
                o_video_src <= (others => '0');
                o_video_vld <= '0';
                o_sof       <= '0';

            elsif i_ce = '1' then

                sel_next := sel_r;
                -- Switch source only on a valid SOF pixel.
                if i_video_vld = '1' and i_sof = '1' then
                    sel_next := i_sel;
                end if;
                sel_idx := to_integer(unsigned(sel_next));

                if i_video_vld = '1' then
                    if sel_idx < G_NUM_VIDEO_SOURCE then
                        o_video_src <= i_video_src(
                            (sel_idx+1)*G_VIDEO_SOURCE_DATA_WIDTH-1 downto
                             sel_idx   *G_VIDEO_SOURCE_DATA_WIDTH
                        );
                    else
                        o_video_src <= (others => '0');
                    end if;
                else
                    o_video_src <= (others => '0');
                end if;

                o_video_vld <= i_video_vld;
                o_sof       <= i_sof;
                sel_r       <= sel_next;

            end if;
        end if;
    end process;

end architecture rtl;
