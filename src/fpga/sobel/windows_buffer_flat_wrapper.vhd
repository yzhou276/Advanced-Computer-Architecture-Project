-------------------------------------------------------------------------------
-- File: window_buffer_flat_wrapper.vhd
--
-- Description:
--   Mixed-language simulation wrapper for window_buffer.
--   Flattens sobel_window_t into std_logic_vector so SV can check it easily.
-------------------------------------------------------------------------------

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity window_buffer_flat_wrapper is
    generic (
        G_DATA_WIDTH   : integer := 8;
        G_LINE_LENGTH  : integer := 16;
        G_NUM_LINE     : integer := 8
    );
    port (
        clk         : in  std_logic;
        reset       : in  std_logic;
        vld         : in  std_logic;
        data        : in  std_logic_vector(G_DATA_WIDTH - 1 downto 0);
        sof         : in  std_logic;
        eol         : in  std_logic;

        vld_out     : out std_logic;
        window_flat : out std_logic_vector(9*G_DATA_WIDTH - 1 downto 0)
    );
end entity;

architecture rtl of window_buffer_flat_wrapper is

    signal window_s : sobel_window_t;

begin

    u_dut : entity work.window_buffer
        generic map (
            G_DATA_WIDTH  => G_DATA_WIDTH,
            G_LINE_LENGTH => G_LINE_LENGTH,
            G_NUM_LINE    => G_NUM_LINE
        )
        port map (
            clk     => clk,
            reset   => reset,
            vld     => vld,
            data    => data,
            sof     => sof,
            eol     => eol,
            vld_out => vld_out,
            window  => window_s
        );

    -- Flatten order:
    --
    -- window_flat[(row*3 + col)*G_DATA_WIDTH +: G_DATA_WIDTH]
    --
    -- row=0: top row
    -- row=1: middle row
    -- row=2: bottom row
    --
    -- col=0: left
    -- col=1: center
    -- col=2: right
    gen_row : for r in 0 to 2 generate
        gen_col : for c in 0 to 2 generate
            window_flat(((r*3 + c + 1)*G_DATA_WIDTH - 1) downto ((r*3 + c)*G_DATA_WIDTH))
                <= window_s(r)(c);
        end generate;
    end generate;

end architecture;
