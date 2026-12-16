------------------------------------------------------------
-- file: sobel_3x3_conv_en.vhd
--
-- Standalone Sobel 3x3 convolution module
--
-- Pipeline:
--   Stage 1: Compute and register Gx and Gy
--   Stage 2: Compute abs(Gx) + abs(Gy), register magnitude
--
-- Input:
--   slide_win is a 3x3 grayscale pixel window:
--
--      slide_win(0)(0)  slide_win(0)(1)  slide_win(0)(2)
--      slide_win(1)(0)  slide_win(1)(1)  slide_win(1)(2)
--      slide_win(2)(0)  slide_win(2)(1)  slide_win(2)(2)
--
-- Sobel kernels:
--
--   Gx = [-1  0  +1
--         -2  0  +2
--         -1  0  +1]
--
--   Gy = [+1 +2 +1
--          0  0  0
--         -1 -2 -1]
--
-- Output:
--   o_mag = abs(Gx) + abs(Gy)
--
-- Notes:
--   - This module outputs full-width Sobel magnitude.
--   - It does not threshold or saturate to 8-bit.
--   - For 8-bit input pixels:
--       max |Gx| or |Gy| = 1020
--       max o_mag        = 2040
------------------------------------------------------------

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

library work;
use work.sobel_edge_detector_pkg.all;

entity sobel_3x3_conv_en is
    port (
        clk         : in  std_logic;
        reset       : in  std_logic;
        en          : in  std_logic;

        i_vld       : in  std_logic;
        slide_win   : in  sobel_window_t;

        o_vld       : out std_logic := '0';
        o_mag       : out std_logic_vector(G_MAG_WIDTH-1 downto 0) := (others => '0')
    );
end entity sobel_3x3_conv_en;

architecture rtl of sobel_3x3_conv_en is

    --------------------------------------------------------------------------
    -- Stage 1 registers:
    --   gx_r and gy_r hold the signed Sobel gradient results.
    --
    -- For 8-bit input pixels:
    --   G_GRAD_WIDTH should normally be 11 bits.
    --
    -- Range needed:
    --   Gx/Gy = -1020 to +1020
    --   signed 11-bit range = -1024 to +1023
    --------------------------------------------------------------------------
    signal gx_r     : signed(G_GRAD_WIDTH - 1 downto 0) := (others => '0');
    signal gy_r     : signed(G_GRAD_WIDTH - 1 downto 0) := (others => '0');

    --------------------------------------------------------------------------
    -- Valid delayed from input to stage 2.
    -- When grad_vld = '1', gx_r and gy_r contain valid gradient values.
    --------------------------------------------------------------------------
    signal grad_vld : std_logic := '0';

begin

    --------------------------------------------------------------------------
    -- Stage 1: Sobel convolution
    --
    -- This stage:
    --   1. Casts unsigned pixels to signed gradient-width values.
    --   2. Computes Gx and Gy using shifts for multiply-by-2 terms.
    --   3. Registers Gx/Gy into gx_r/gy_r.
    --------------------------------------------------------------------------
    gradient_proc : process (clk)
        -- Pixel variables extended to signed gradient width.
        variable p00  : signed(G_GRAD_WIDTH - 1 downto 0);
        variable p01  : signed(G_GRAD_WIDTH - 1 downto 0);
        variable p02  : signed(G_GRAD_WIDTH - 1 downto 0);

        variable p10  : signed(G_GRAD_WIDTH - 1 downto 0);
        variable p12  : signed(G_GRAD_WIDTH - 1 downto 0);

        variable p20  : signed(G_GRAD_WIDTH - 1 downto 0);
        variable p21  : signed(G_GRAD_WIDTH - 1 downto 0);
        variable p22  : signed(G_GRAD_WIDTH - 1 downto 0);

        variable v_gx : signed(G_GRAD_WIDTH - 1 downto 0);
        variable v_gy : signed(G_GRAD_WIDTH - 1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                gx_r     <= (others => '0');
                gy_r     <= (others => '0');
                grad_vld <= '0';

            elsif en = '1' then
                ------------------------------------------------------------------
                -- Default invalid each enabled cycle unless i_vld is asserted.
                ------------------------------------------------------------------
                grad_vld <= i_vld;

                if i_vld = '1' then

                    --------------------------------------------------------------
                    -- Convert 8-bit unsigned grayscale pixels into signed
                    -- gradient-width values. The pixels themselves are still
                    -- non-negative; signed type is used because Gx/Gy can be
                    -- negative after convolution.
                    --------------------------------------------------------------
                    p00 := signed(resize(unsigned(slide_win(0)(0)), G_GRAD_WIDTH));
                    p01 := signed(resize(unsigned(slide_win(0)(1)), G_GRAD_WIDTH));
                    p02 := signed(resize(unsigned(slide_win(0)(2)), G_GRAD_WIDTH));

                    p10 := signed(resize(unsigned(slide_win(1)(0)), G_GRAD_WIDTH));
                    p12 := signed(resize(unsigned(slide_win(1)(2)), G_GRAD_WIDTH));

                    p20 := signed(resize(unsigned(slide_win(2)(0)), G_GRAD_WIDTH));
                    p21 := signed(resize(unsigned(slide_win(2)(1)), G_GRAD_WIDTH));
                    p22 := signed(resize(unsigned(slide_win(2)(2)), G_GRAD_WIDTH));

                    --------------------------------------------------------------
                    -- Sobel Gx:
                    --
                    --   -p00 + p02
                    --   -2*p10 + 2*p12
                    --   -p20 + p22
                    --
                    -- shift_left(x, 1) is multiply by 2.
                    --------------------------------------------------------------
                    v_gx :=
                        -p00 + p02
                        - shift_left(p10, 1) + shift_left(p12, 1)
                        - p20 + p22;

                    --------------------------------------------------------------
                    -- Sobel Gy:
                    --
                    --    p00 + 2*p01 + p02
                    --   -p20 - 2*p21 - p22
                    --------------------------------------------------------------
                    v_gy :=
                         p00 + shift_left(p01, 1) + p02
                        -p20 - shift_left(p21, 1) - p22;

                    gx_r <= v_gx;
                    gy_r <= v_gy;

                else
                    gx_r <= (others => '0');
                    gy_r <= (others => '0');
                end if;
            end if;
        end if;
    end process gradient_proc;


    --------------------------------------------------------------------------
    -- Stage 2: Absolute value and magnitude approximation
    --
    -- This stage:
    --   1. Computes abs(Gx)
    --   2. Computes abs(Gy)
    --   3. Computes magnitude approximation:
    --
    --        mag = abs(Gx) + abs(Gy)
    --
    -- Output is full-width G_MAG_WIDTH.
    --------------------------------------------------------------------------
    abs_and_sum_proc : process (clk)
        variable v_abs_gx : unsigned(G_GRAD_WIDTH - 1 downto 0);
        variable v_abs_gy : unsigned(G_GRAD_WIDTH - 1 downto 0);
        variable v_mag    : unsigned(G_MAG_WIDTH  - 1 downto 0);
    begin
        if rising_edge(clk) then
            if reset = '1' then
                o_vld <= '0';
                o_mag <= (others => '0');
            elsif en = '1' then
                if grad_vld = '1' then

                    --------------------------------------------------------------
                    -- abs(Gx)
                    --------------------------------------------------------------
                    if gx_r < 0 then
                        v_abs_gx := unsigned(-gx_r);
                    else
                        v_abs_gx := unsigned(gx_r);
                    end if;

                    --------------------------------------------------------------
                    -- abs(Gy)
                    --------------------------------------------------------------
                    if gy_r < 0 then
                        v_abs_gy := unsigned(-gy_r);
                    else
                        v_abs_gy := unsigned(gy_r);
                    end if;

                    --------------------------------------------------------------
                    -- Full-width Sobel magnitude approximation.
                    --
                    -- For 8-bit input:
                    --   max abs_gx = 1020
                    --   max abs_gy = 1020
                    --   max v_mag  = 2040
                    --------------------------------------------------------------
                    v_mag := resize(v_abs_gx, G_MAG_WIDTH)
                           + resize(v_abs_gy, G_MAG_WIDTH);

                    o_mag <= std_logic_vector(v_mag);
                    o_vld <= '1';

                else
                    o_vld <= '0';
                end if;
            end if;
        end if;
    end process abs_and_sum_proc;

end architecture rtl;
