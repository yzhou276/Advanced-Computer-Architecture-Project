------------------------------------------------------------
-- file: sobel_frame_en_v2
--
-- Author: Yuchen Zhou
--
-- Description:
--   Top-level Sobel frame
--
-- Standard: VHDL-2008
--
-- Modification:
--
------------------------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity sobel_frame_en_v2 is
    generic (
        constant C_LINE_LENGTH  : integer := 640;
        constant C_NUM_LINE     : integer := 480
    );
    port (
        clk             : in    std_logic;
        reset           : in    std_logic;
        en              : in    std_logic;
        -- Input grayscale/rgb pixel stream (aligned)
        vld             : in    std_logic;
        grayscale       : in    std_logic_vector(G_PIXEL_WIDTH - 1 downto 0);           -- grayscale
        rgb             : in    std_logic_vector(G_PIXEL_WIDTH * 3 - 1 downto 0);       -- rgb
        sof             : in    std_logic;                                              -- start of frame
        eol             : in    std_logic;                                              -- end of line
        -- Sobel threshold in full magnitude width
        edge_threshold  : in    std_logic_vector(G_MAG_WIDTH - 1 downto 0);
        -- Output Sobel frame stream
        sobel_vld       : out   std_logic;
        sobel_edge      : out   std_logic;
        sobel_sof       : out   std_logic;
        sobel_eol       : out   std_logic;
        rgb_out         : out   std_logic_vector(G_PIXEL_WIDTH * 3 - 1 downto 0);       -- rgb aligned to sobel
        grayscale_out   : out   std_logic_vector(G_PIXEL_WIDTH - 1 downto 0)            -- grayscale aligned to sobel
    );
end entity sobel_frame_en_v2;

architecture rtl of sobel_frame_en_v2 is

    constant    C_EDGE_DETECT_DELAY     :   integer                                                 :=  5;
    constant    C_FRAME_DELAY           :   integer                                                 :=  C_EDGE_DETECT_DELAY + C_LINE_LENGTH;
    constant    C_FRAME_DELAY_WIDTH     :   integer                                                 :=  integer(ceil(log2(real(C_FRAME_DELAY))));
    constant    C_FRAME_HOR_WIDTH       :   integer                                                 :=  integer(ceil(log2(real(C_LINE_LENGTH))));
    constant    C_FRAME_VER_WIDTH       :   integer                                                 :=  integer(ceil(log2(real(C_NUM_LINE))));

    -- buffer ram address width for rgb and grayscale data for output alignment
    constant    C_DATA_BUFFER_RAM_WIDTH :   integer                                                 :=  integer(ceil(log2(real(C_LINE_LENGTH))));
    constant    C_DATA_BUFFER_WIDTH     :   integer                                                 :=  (G_PIXEL_WIDTH * 4);

    signal      frame_delay_counter     :   unsigned(C_FRAME_DELAY_WIDTH-1 downto 0)                :=  (others => '0');
    signal      delay_en                :   std_logic                                               :=  '0';
    signal      frame_timing_en         :   std_logic                                               :=  '0';

    signal      edge_detector_vld       :   std_logic                                               := '0';
    signal      edge_detector_out       :   std_logic                                               := '0';

    signal      frame_hor_counter       :   unsigned(C_FRAME_HOR_WIDTH-1 downto 0)                  :=  (others => '0');
    signal      frame_ver_counter       :   unsigned(C_FRAME_VER_WIDTH-1 downto 0)                  :=  (others => '0');
    signal      frame_gen               :   std_logic                                               := '0';

    -- buffer ram signals
    signal      buf_data                :   std_logic_vector(C_DATA_BUFFER_WIDTH-1 downto 0)        :=  (others => '0');
    signal      buf_wr_addr             :   unsigned(C_DATA_BUFFER_RAM_WIDTH-1 downto 0)            :=  (others => '0');
    signal      buf_wr_en               :   std_logic                                               :=  '0';

    signal      buf_rd_en               :   std_logic                                               :=  '0';
    signal      buf_rd_addr             :   unsigned(C_DATA_BUFFER_RAM_WIDTH-1 downto 0)            :=  (others => '0');
    signal      buf_rd_data             :   std_logic_vector(C_DATA_BUFFER_WIDTH-1 downto 0)        :=  (others => '0');

    signal      frame_last_pixel        :   std_logic                                               := '0';

begin

    sobel_edge_detector_inst: entity work.sobel_edge_detector_en
     generic map(
        C_LINE_LENGTH   => C_LINE_LENGTH,
        C_NUM_LINE      => C_NUM_LINE
    )
     port map(
        clk             => clk,
        reset           => reset,
        en              => en,
        vld             => vld,
        data            => grayscale,
        sof             => sof,
        eol             => eol,
        edge_threshold  => edge_threshold,
        vld_out         => edge_detector_vld,
        is_edge         => edge_detector_out
    );

    frame_delay_ctrl: process(clk)
    begin
        if rising_edge(clk) then
            if (reset = '1') then
                frame_delay_counter <= ((others => '0'));   -- reset the frame delay counter
                delay_en            <= '0';
                frame_timing_en     <= '0';
            elsif en = '1' then
                -- start of frame
                if (sof = '1' and vld = '1') then
                    frame_delay_counter <= (others => '0');
                    delay_en            <= '1';
                end if;

                frame_timing_en <= '0';
                if (delay_en = '1') then
                    frame_delay_counter <= frame_delay_counter + 1;
                    if (to_integer(frame_delay_counter) = C_FRAME_DELAY - 1) then
                        delay_en <= '0';
                        frame_timing_en <= '1';
                    end if;
                end if;
            end if;
        end if;
    end process frame_delay_ctrl;

    frame_timing_gen: process(clk)
    begin
        if rising_edge(clk) then
            if (reset = '1') then
                    frame_hor_counter   <=  ((others => '0'));
                    frame_ver_counter   <=  ((others => '0'));
                    frame_gen           <=  '0';
            elsif en = '1' then
                if (frame_timing_en = '1') then
                    frame_hor_counter   <=  ((others => '0'));
                    frame_ver_counter   <=  ((others => '0'));
                    frame_gen           <=  '1';
                else
                    if frame_gen = '1' then
                        if to_integer(frame_hor_counter) = C_LINE_LENGTH - 1 then
                            frame_hor_counter <= (others => '0');
                            if to_integer(frame_ver_counter) = C_NUM_LINE - 1 then
                                frame_ver_counter <= (others => '0');
                                frame_gen         <= '0';
                            else
                                frame_ver_counter <= frame_ver_counter + 1;
                            end if;
                        else
                            frame_hor_counter <= frame_hor_counter + 1;
                        end if;
                    end if;
                end if;
            end if;
        end if;
    end process frame_timing_gen;

    -- sof logic
    sobel_vld   <=  frame_gen;
    sobel_sof   <=  '1' when (frame_gen = '1') and (to_integer(frame_hor_counter) = 0) and (to_integer(frame_ver_counter) = 0) else '0';
    sobel_eol   <=  '1' when (frame_gen = '1') and (to_integer(frame_hor_counter) = C_LINE_LENGTH - 1) else '0';
    process (all)
    begin
        sobel_edge <= '0';

        if frame_gen = '1' then

            -- Inner Sobel region only.
            -- Border pixels remain zero:
            --   row 0
            --   row C_NUM_LINE-1
            --   col 0
            --   col C_LINE_LENGTH-1
            if (to_integer(frame_ver_counter) > 0) and
            (to_integer(frame_ver_counter) < C_NUM_LINE - 1) and
            (to_integer(frame_hor_counter) > 0) and
            (to_integer(frame_hor_counter) < C_LINE_LENGTH - 1) then

                if edge_detector_vld = '1' then
                    sobel_edge <= edge_detector_out;
                end if;

            end if;
        end if;
    end process;

    buf_data        <=  grayscale & rgb;
    buf_wr_en       <=  vld;

    -- increment the buffer write address
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                buf_wr_addr <= (others => '0');
            elsif ((en = '1') and (vld = '1')) then
                buf_wr_addr <= buf_wr_addr + 1;
            end if;
        end if;
    end process;

    frame_last_pixel <= '1' when (to_integer(frame_hor_counter) = C_LINE_LENGTH - 1) and (to_integer(frame_ver_counter) = C_NUM_LINE - 1) else '0';

    buf_rd_en <= '1' when (frame_timing_en = '1') or ((frame_gen = '1') and (frame_last_pixel = '0')) else '0';

    -- Re-synchronize the RGB/grayscale circular-buffer read pointer at the
    -- start of every valid input frame.
    --
    -- If the incoming video stream is interrupted or restarted in the middle
    -- of a frame, buf_rd_addr may no longer have the intended relationship
    -- with buf_wr_addr. This causes the delayed RGB and grayscale pixels to
    -- become horizontally shifted relative to the Sobel output.
    --
    -- On the valid SOF cycle, reload buf_rd_addr from the current write
    -- address to restore the pointer relationship for the new frame.
    -- During the rest of the frame, preserve the normal read-address
    -- increment behavior controlled by buf_rd_en.
    --
    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                buf_rd_addr <= (others => '0');

            elsif en = '1' then
                if (sof = '1') and (vld = '1') and (frame_gen = '0') then
                    buf_rd_addr <= buf_wr_addr;

                elsif buf_rd_en = '1' then
                    buf_rd_addr <= buf_rd_addr + 1;
                end if;
            end if;
        end if;
    end process;

    simple_dual_port_ram_en_inst: entity work.simple_dual_port_ram_en
    generic map(
        G_ADDR_WIDTH    => C_DATA_BUFFER_RAM_WIDTH,
        G_DATA_WIDTH    => C_DATA_BUFFER_WIDTH
    )
    port map(
        clk             => clk,
        en              => en,
        wr_addr         => std_logic_vector(buf_wr_addr),
        wr_data         => buf_data,
        wr_en           => buf_wr_en,
        rd_addr         => std_logic_vector(buf_rd_addr),
        rd_en           => buf_rd_en,
        rd_data         => buf_rd_data
    );

    grayscale_out   <=  buf_rd_data(C_DATA_BUFFER_WIDTH-1 downto 3*G_PIXEL_WIDTH);
    rgb_out         <=  buf_rd_data(3*G_PIXEL_WIDTH-1     downto 0);


end architecture rtl;
