-------------------------------------------------------------------------------
-- File: simple_dual_port_ram
--
-- Author: Yuchen Zhou
--
-- Description: Simple Dual Port RAM
--
-------------------------------------------------------------------------------
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;

entity simple_dual_port_ram_en is
    generic (
        G_ADDR_WIDTH  :   integer :=  12; -- RAM address width
        G_DATA_WIDTH  :   integer :=  8
    );
    port (
        clk         :   in  std_logic;                                                      -- system clock
        en          :   in  std_logic;                                                      -- clock enable
        wr_addr     :   in  std_logic_vector(G_ADDR_WIDTH-1 downto 0);                      -- write address
        wr_data     :   in  std_logic_vector(G_DATA_WIDTH-1 downto 0);                      -- write data
        wr_en       :   in  std_logic;                                                      -- write enable
        rd_addr     :   in  std_logic_vector(G_ADDR_WIDTH-1 downto 0);                      -- read address
        rd_en       :   in  std_logic;                                                      -- read enable
        rd_data     :   out std_logic_vector(G_DATA_WIDTH-1 downto 0) := (others => '0')    -- read data out
    );
end entity simple_dual_port_ram_en;

architecture rtl of simple_dual_port_ram_en is
    -- constant declaration
    constant C_RAM_DEPTH  :   natural :=  2**G_ADDR_WIDTH;                                  -- RAM depth

    -- signal type declaration
    type ram_type is array (0 to C_RAM_DEPTH-1) of std_logic_vector(G_DATA_WIDTH-1 downto 0);
    signal mem : ram_type := (others => (others => '0'));

begin
    -- memory write
    mem_write: process(clk)
    begin
        if rising_edge(clk) then
            if (en = '1' and wr_en = '1') then
                mem(to_integer(unsigned(wr_addr)))  <= wr_data;
            end if;
        end if;
    end process mem_write;

    -- memory read
    mem_read: process(clk)
    begin
        if rising_edge(clk) then
            if (en = '1' and rd_en = '1') then
                rd_data <= mem(to_integer(unsigned(rd_addr)));
            end if;
        end if;
    end process mem_read;


end architecture rtl;
