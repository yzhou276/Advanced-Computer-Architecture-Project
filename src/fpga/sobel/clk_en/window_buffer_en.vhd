-------------------------------------------------------------------------------
-- File: window_buffer_en.vhd
--
-- Author: Yuchen Zhou
--
-- Description: window buffer logic
--
-- Standard: VHDL-2008
--
-------------------------------------------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity window_buffer_en is
    generic (
        constant G_DATA_WIDTH   : integer :=  8;
        constant G_LINE_LENGTH  : integer :=  640;
        constant G_NUM_LINE     : integer :=  480
    );
    port (
        clk     :   in  std_logic;
        reset   :   in  std_logic;
        en      :   in  std_logic;                                      -- clock enable
        vld     :   in  std_logic;                                      -- data valid
        data    :   in  std_logic_vector(G_DATA_WIDTH - 1 downto 0);    -- data
        sof     :   in  std_logic;                                      -- start of frame
        eol     :   in  std_logic;                                      -- end of line
        vld_out :   out std_logic := '0';                               -- valid output
        window  :   out sobel_window_t                                  -- valid window
    );
end entity window_buffer_en;

architecture rtl of window_buffer_en is
    constant C_RAM_ADDR_WIDTH       : integer := integer(ceil(log2(real(G_LINE_LENGTH))));
    constant C_HORIZONTAL_CNT_WIDTH : integer := integer(ceil(log2(real(G_LINE_LENGTH))));
    constant C_VERTICAL_CNT_WIDTH   : integer := integer(ceil(log2(real(G_NUM_LINE))));

    -- window shift logic signals
    signal   horizontal_pixel_cnt   : unsigned(C_HORIZONTAL_CNT_WIDTH-1 downto 0)       :=  (others => '0');
    signal   vertical_pixel_cnt     : unsigned(C_VERTICAL_CNT_WIDTH-1 downto 0)         :=  (others => '0');

    -- window valid control signals
    ---- line buffer 0 signals (one line above)
    signal  line_buffer_0_wr_addr   : std_logic_vector(C_RAM_ADDR_WIDTH - 1 downto 0)   :=  (others => '0');
    signal  line_buffer_0_wr_en     : std_logic := '0';
    signal  line_buffer_0_wr_data   : std_logic_vector(G_DATA_WIDTH - 1 downto 0)       :=  (others => '0');
    signal  line_buffer_0_rd_addr   : std_logic_vector(C_RAM_ADDR_WIDTH - 1 downto 0)   :=  (others => '0');
    signal  line_buffer_0_rd_en     : STD_LOGIC := '0';
    signal  line_buffer_0_rd_data   : std_logic_vector(G_DATA_WIDTH - 1 downto 0)       :=  (others => '0');
    ---- line buffer 1 signals (two line above)
    signal  line_buffer_1_wr_addr   : std_logic_vector(C_RAM_ADDR_WIDTH - 1 downto 0)   :=  (others => '0');
    signal  line_buffer_1_wr_en     : std_logic := '0';
    signal  line_buffer_1_wr_data   : std_logic_vector(G_DATA_WIDTH - 1 downto 0)       :=  (others => '0');
    signal  line_buffer_1_rd_addr   : std_logic_vector(C_RAM_ADDR_WIDTH - 1 downto 0)   :=  (others => '0');
    signal  line_buffer_1_rd_en     : STD_LOGIC := '0';
    signal  line_buffer_1_rd_data   : std_logic_vector(G_DATA_WIDTH - 1 downto 0)       :=  (others => '0');

    type    wr_addr_sr              is array(0 to 1) of std_logic_vector(C_RAM_ADDR_WIDTH - 1 downto 0);
    signal  line_buf_1_wr_addr_de   : wr_addr_sr                                        :=  (others => (others => '0'));
    signal  line_buf_1_wr_en_de     : std_logic_vector(1 downto 0)                      :=  ((others => '0'));

    ---- window shift register
    type    pixel_sr                is array(natural range <>) of std_logic_vector(G_DATA_WIDTH - 1 downto 0);
    signal cur_line                 : pixel_sr(0 to 4)                                  :=  (others  => (others => '0'));
    signal prev_line                : pixel_sr(0 to 3)                                  :=  (others  => (others => '0'));
    signal prev_prev_line           : pixel_sr(0 to 2)                                  :=  (others  => (others => '0'));

    ---- input vld
    signal vld_pipe                 : std_logic_vector(1 downto 0) := (others => '0');
    signal window_shift_en          : std_logic;

    ---- output
    signal  window_output           : sobel_window_t                                    :=  (others => (others => (others => '0')));
    signal  vld_out_sr              : std_logic_vector(2 downto 0)                      :=  (others => '0');

begin

    line_buffer_0: entity work.simple_dual_port_ram_en
    generic map(
        G_ADDR_WIDTH => C_RAM_ADDR_WIDTH,
        G_DATA_WIDTH => G_DATA_WIDTH
    )
    port map(
        clk         => clk,
        en          => en,
        wr_addr     => line_buffer_0_wr_addr,
        wr_data     => line_buffer_0_wr_data,
        wr_en       => line_buffer_0_wr_en,
        rd_addr     => line_buffer_0_rd_addr,
        rd_en       => line_buffer_0_rd_en,
        rd_data     => line_buffer_0_rd_data
    );

    line_buffer_1: entity work.simple_dual_port_ram_en
    generic map(
        G_ADDR_WIDTH => C_RAM_ADDR_WIDTH,
        G_DATA_WIDTH => G_DATA_WIDTH
    )
    port map(
        clk         => clk,
        en          => en,
        wr_addr     => line_buffer_1_wr_addr,
        wr_data     => line_buffer_1_wr_data,
        wr_en       => line_buffer_1_wr_en,
        rd_addr     => line_buffer_1_rd_addr,
        rd_en       => line_buffer_1_rd_en,
        rd_data     => line_buffer_1_rd_data
    );

    -- window shift logic
    window_shift_logic: process (clk)
        variable horizontal_cnt_var  :  unsigned(C_HORIZONTAL_CNT_WIDTH-1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                horizontal_pixel_cnt    <= ((others => '0'));
                vertical_pixel_cnt      <= ((others => '0'));
            else
                if (en = '1' and vld = '1') then
                    if (sof = '1') then
                        -- reset pixel counter
                        -- when the `sof` is asserted
                        horizontal_pixel_cnt    <= to_unsigned(1, C_HORIZONTAL_CNT_WIDTH);
                        vertical_pixel_cnt      <= ((others => '0'));
                    elsif (eol = '1') then
                        -- reset horizontal pixel counter when end of line is asserted
                        -- increment the vertical pixel (line) counter
                        horizontal_pixel_cnt    <= (((others => '0')));
                        vertical_pixel_cnt      <= vertical_pixel_cnt + 1;
                    else
                        -- otherwise, increment the horizontal pixel counter
                        horizontal_cnt_var := horizontal_pixel_cnt + 1;
                        -- theoretically, eol comes along the last the pixel of a line
                        -- we don't need to reset the horizontal counter manually due to the previous case
                        -- however, add the following logic to prevent exceeding G_LINE_LENGTH
                        if horizontal_cnt_var = to_unsigned(G_LINE_LENGTH, C_HORIZONTAL_CNT_WIDTH) then
                            horizontal_cnt_var := (others => '0');
                        end if;

                        horizontal_pixel_cnt <= horizontal_cnt_var;
                    end if;
                end if;
            end if;
        end if;
    end process window_shift_logic;

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                vld_pipe <= (others => '0');
            elsif en = '1' then
                vld_pipe <= vld_pipe(0) & vld;
            end if;
        end if;
    end process;

    window_shift_en <= vld or vld_pipe(0) or vld_pipe(1);

    process (clk)
    begin
        if rising_edge(clk) then
            if (en = '1' and window_shift_en = '1') then
                cur_line(1 to cur_line'high)                <= cur_line(0 to cur_line'high - 1);
                cur_line(0)                                 <= data;
                prev_line(1 to prev_line'high)              <= prev_line(0 to prev_line'high - 1);
                prev_line(0)                                <= line_buffer_0_rd_data;
                prev_prev_line(1 to prev_prev_line'high)    <= prev_prev_line(0 to prev_prev_line'high - 1);
                prev_prev_line(0)                           <= line_buffer_1_rd_data;
            end if;
        end if;
    end process;

    -- window valid control logic
    -- the output is valid when the the pixel horizontal counter is greater than or equal to 2 and the pixel
    -- vertical counter is greater than or equal to 2
    --------------------------------------------------------------
    -- p00, p01, p02, p03, p04, p05, p06, p07, p08, p09
    -- p10, p11, p12, p13, p14, p15, p16, p17, p18, p19
    -- p20, p21, p22, p23, p24, p25, p26, p27, p28, p29
    -- p30, p31, p32, p33, p34, p35, p36, p37, p38, p39
    -- p40, p41, p42, p43, p44, p45, p46, p47, p48, p49
    -- p50, p51, p52, p53, p54, p55, p56, p57, p58, p59
    -- p60, p61, p62, p63, p64, p65, p66, p67, p68, p69
    --------------------------------------------------------------
    -- invalid, invalid, invalid, invalid, invalid, invalid, invalid, invalid, invalid, invalid,
    -- invalid, invalid, invalid, invalid, invalid, invalid, invalid, invalid, invalid, invalid,
    -- invalid, invalid, valid, valid, valid, valid, valid, valid, valid, valid
    -- invalid, invalid, valid, valid, valid, valid, valid, valid, valid, valid
    -- invalid, invalid, valid, valid, valid, valid, valid, valid, valid, valid
    -- invalid, invalid, valid, valid, valid, valid, valid, valid, valid, valid
    -- invalid, invalid, valid, valid, valid, valid, valid, valid, valid, valid

    process (clk)
        variable window_valid_raw : std_logic;
    begin
        if rising_edge(clk) then
            if reset = '1' then
                vld_out_sr <= (others => '0');

            else
                window_valid_raw := '0';

                if (to_integer(horizontal_pixel_cnt) >= 2 and
                    to_integer(vertical_pixel_cnt)   >= 2 and
                    vld = '1') then
                    window_valid_raw := '1';
                end if;

                vld_out_sr <= vld_out_sr(vld_out_sr'high-1 downto 0) & window_valid_raw;
            end if;
        end if;
    end process;

    vld_out <= vld_out_sr(vld_out_sr'high);

    -- ram write & read logic
    ---- line buffer 0  (one line above)
    ---- reading and writing from the same ram spot in line buffer0 when the input valid is asserted
    line_buffer_0_wr_addr   <=  std_logic_vector(horizontal_pixel_cnt);
    line_buffer_0_wr_en     <=  vld and en;
    line_buffer_0_wr_data   <=  data;
    line_buffer_0_rd_addr   <=  std_logic_vector(horizontal_pixel_cnt);
    line_buffer_0_rd_en     <=  vld and en;

    ---- line buffer 1  (two lines above)
    ---- register the write/read address and write vld due to 1 cycle latency
    process (clk)
    begin
        if rising_edge(clk) then
            if reset = '1' then
                line_buffer_1_wr_addr   <=  (others => '0');
                line_buffer_1_wr_en     <=  '0';
                line_buffer_1_rd_addr   <=  (others => '0');
                line_buffer_1_rd_en     <=  '0';
            elsif en = '1' then
                line_buffer_1_wr_addr   <=  std_logic_vector(horizontal_pixel_cnt);
                line_buffer_1_wr_en     <=  vld;
                line_buffer_1_rd_addr   <=  std_logic_vector(horizontal_pixel_cnt);
                line_buffer_1_rd_en     <=  vld;
            end if;
        end if;
    end process;
    line_buffer_1_wr_data           <=  line_buffer_0_rd_data;


    -- output assignment
    --                window
    --         0         1         2
    --    ------------------------------------
    --  0 |         |         |         |       -- prev_prev_line
    --    ------------------------------------
    --  1 |         |         |         |       -- prev_line
    --    ------------------------------------
    --  2 |         |         |         |       -- cur_line
    --    ------------------------------------
    --

    window_output(2)(2)             <=  cur_line(2);
    window_output(2)(1)             <=  cur_line(3);
    window_output(2)(0)             <=  cur_line(4);
    window_output(1)(2)             <=  prev_line(1);
    window_output(1)(1)             <=  prev_line(2);
    window_output(1)(0)             <=  prev_line(3);
    window_output(0)(2)             <=  prev_prev_line(0);
    window_output(0)(1)             <=  prev_prev_line(1);
    window_output(0)(0)             <=  prev_prev_line(2);

    window                          <=  window_output;

end architecture rtl;
