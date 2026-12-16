-------------------------------------------------------------------------------
--  File: sobel_edge_detector_pkg.vhd
--
--  Author: Yuchen Zhou
--
--  Description: Sobel Edge Detection package
--
--  Standard: VHDL-2008
-------------------------------------------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

package sobel_edge_detector_pkg is

    ----------------------------------------------------------
    --  Definitions and Constants
    ----------------------------------------------------------
    constant G_PIXEL_WIDTH      : integer :=  8;
    -- C_GRAD_WIDTH = signed Gx/Gy width
    -- C_MAG_WIDTH  = unsigned abs(Gx)+abs(Gy) width
    constant G_GRAD_WIDTH       : natural := G_PIXEL_WIDTH + 3;
    constant G_MAG_WIDTH        : natural := G_PIXEL_WIDTH + 4;


    subtype pixel_t is std_logic_vector(G_PIXEL_WIDTH-1 downto 0);
    -- 1-D array: one row of 3 pixels
    type pixel_row_t is array (0 to 2) of pixel_t;
    -- 2-D matrix using array of arrays: 3 rows x 3 cols
    type sobel_window_t is array (0 to 2) of pixel_row_t;


end package sobel_edge_detector_pkg;
