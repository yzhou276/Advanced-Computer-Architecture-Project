/*
 * file: ov7670_vdma_top.v
 *
 * author: Yuchen Zhou
 *
 * description: ov7670 -> vdma -> video processing pipeline -> vga display (sliding switch display selection)
 *
 * standard: verilog
 *
 */

`timescale 1 ps / 1 ps

module ov7670_vdma_top
   (DDR_addr,
    DDR_ba,
    DDR_cas_n,
    DDR_ck_n,
    DDR_ck_p,
    DDR_cke,
    DDR_cs_n,
    DDR_dm,
    DDR_dq,
    DDR_dqs_n,
    DDR_dqs_p,
    DDR_odt,
    DDR_ras_n,
    DDR_reset_n,
    DDR_we_n,
    FIXED_IO_ddr_vrn,
    FIXED_IO_ddr_vrp,
    FIXED_IO_mio,
    FIXED_IO_ps_clk,
    FIXED_IO_ps_porb,
    FIXED_IO_ps_srstb,
    HB,
    HSYNC,
    RESET,
    SOURCE_SEL,
    VGA_BLUE,
    VGA_GREEN,
    VGA_RED,
    VSYNC,
    XCLK_HB,
    clk_locked,
    iic_0_scl_io,
    iic_0_sda_io,
    ov7670_data,
    ov7670_href,
    ov7670_pclk,
    ov7670_pwdn,
    ov7670_reset,
    ov7670_vsync,
    ov7670_xclk);
  inout [14:0]DDR_addr;
  inout [2:0]DDR_ba;
  inout DDR_cas_n;
  inout DDR_ck_n;
  inout DDR_ck_p;
  inout DDR_cke;
  inout DDR_cs_n;
  inout [3:0]DDR_dm;
  inout [31:0]DDR_dq;
  inout [3:0]DDR_dqs_n;
  inout [3:0]DDR_dqs_p;
  inout DDR_odt;
  inout DDR_ras_n;
  inout DDR_reset_n;
  inout DDR_we_n;
  inout FIXED_IO_ddr_vrn;
  inout FIXED_IO_ddr_vrp;
  inout [53:0]FIXED_IO_mio;
  inout FIXED_IO_ps_clk;
  inout FIXED_IO_ps_porb;
  inout FIXED_IO_ps_srstb;
  output [2:0]HB;
  output HSYNC;
  input [0:0]RESET;
  input [1:0]SOURCE_SEL;
  output [3:0]VGA_BLUE;
  output [3:0]VGA_GREEN;
  output [3:0]VGA_RED;
  output VSYNC;
  output [0:0]XCLK_HB;
  output clk_locked;
  inout iic_0_scl_io;
  inout iic_0_sda_io;
  input [7:0]ov7670_data;
  input ov7670_href;
  input ov7670_pclk;
  output [0:0]ov7670_pwdn;
  output [0:0]ov7670_reset;
  input ov7670_vsync;
  output ov7670_xclk;

  wire [14:0]DDR_addr;
  wire [2:0]DDR_ba;
  wire DDR_cas_n;
  wire DDR_ck_n;
  wire DDR_ck_p;
  wire DDR_cke;
  wire DDR_cs_n;
  wire [3:0]DDR_dm;
  wire [31:0]DDR_dq;
  wire [3:0]DDR_dqs_n;
  wire [3:0]DDR_dqs_p;
  wire DDR_odt;
  wire DDR_ras_n;
  wire DDR_reset_n;
  wire DDR_we_n;
  wire FIXED_IO_ddr_vrn;
  wire FIXED_IO_ddr_vrp;
  wire [53:0]FIXED_IO_mio;
  wire FIXED_IO_ps_clk;
  wire FIXED_IO_ps_porb;
  wire FIXED_IO_ps_srstb;
  wire [2:0]HB;
  wire HSYNC;
  wire [0:0]RESET;
  wire [1:0]SOURCE_SEL;
  wire [3:0]VGA_BLUE;
  wire [3:0]VGA_GREEN;
  wire [3:0]VGA_RED;
  wire VSYNC;
  wire [0:0]XCLK_HB;
  wire clk_locked;
  wire iic_0_scl_i;
  wire iic_0_scl_io;
  wire iic_0_scl_o;
  wire iic_0_scl_t;
  wire iic_0_sda_i;
  wire iic_0_sda_io;
  wire iic_0_sda_o;
  wire iic_0_sda_t;
  wire [7:0]ov7670_data;
  wire ov7670_href;
  wire ov7670_pclk;
  wire [0:0]ov7670_pwdn;
  wire [0:0]ov7670_reset;
  wire ov7670_vsync;
  wire ov7670_xclk;

  IOBUF iic_0_scl_iobuf
       (.I(iic_0_scl_o),
        .IO(iic_0_scl_io),
        .O(iic_0_scl_i),
        .T(iic_0_scl_t));
  IOBUF iic_0_sda_iobuf
       (.I(iic_0_sda_o),
        .IO(iic_0_sda_io),
        .O(iic_0_sda_i),
        .T(iic_0_sda_t));
  vdma_ov7670_v1 vdma_ov7670_v1_i
       (.DDR_addr(DDR_addr),
        .DDR_ba(DDR_ba),
        .DDR_cas_n(DDR_cas_n),
        .DDR_ck_n(DDR_ck_n),
        .DDR_ck_p(DDR_ck_p),
        .DDR_cke(DDR_cke),
        .DDR_cs_n(DDR_cs_n),
        .DDR_dm(DDR_dm),
        .DDR_dq(DDR_dq),
        .DDR_dqs_n(DDR_dqs_n),
        .DDR_dqs_p(DDR_dqs_p),
        .DDR_odt(DDR_odt),
        .DDR_ras_n(DDR_ras_n),
        .DDR_reset_n(DDR_reset_n),
        .DDR_we_n(DDR_we_n),
        .FIXED_IO_ddr_vrn(FIXED_IO_ddr_vrn),
        .FIXED_IO_ddr_vrp(FIXED_IO_ddr_vrp),
        .FIXED_IO_mio(FIXED_IO_mio),
        .FIXED_IO_ps_clk(FIXED_IO_ps_clk),
        .FIXED_IO_ps_porb(FIXED_IO_ps_porb),
        .FIXED_IO_ps_srstb(FIXED_IO_ps_srstb),
        .HB(HB),
        .HSYNC(HSYNC),
        .RESET(RESET),
        .SOURCE_SEL(SOURCE_SEL),
        .VGA_BLUE(VGA_BLUE),
        .VGA_GREEN(VGA_GREEN),
        .VGA_RED(VGA_RED),
        .VSYNC(VSYNC),
        .XCLK_HB(XCLK_HB),
        .clk_locked(clk_locked),
        .iic_0_scl_i(iic_0_scl_i),
        .iic_0_scl_o(iic_0_scl_o),
        .iic_0_scl_t(iic_0_scl_t),
        .iic_0_sda_i(iic_0_sda_i),
        .iic_0_sda_o(iic_0_sda_o),
        .iic_0_sda_t(iic_0_sda_t),
        .ov7670_data(ov7670_data),
        .ov7670_href(ov7670_href),
        .ov7670_pclk(ov7670_pclk),
        .ov7670_pwdn(ov7670_pwdn),
        .ov7670_reset(ov7670_reset),
        .ov7670_vsync(ov7670_vsync),
        .ov7670_xclk(ov7670_xclk));

    ov7670_sccb_rst_pwr_ila ov7670_sccb_rst_pwr_ila_inst (
        .clk(ov7670_xclk),    // input wire clk

        .probe0(iic_0_scl_i), // input wire [0:0]  probe0
        .probe1(iic_0_sda_i), // input wire [0:0]  probe1
        .probe2(ov7670_pwdn), // input wire [0:0]  probe2
        .probe3(ov7670_reset) // input wire [0:0]  probe3
    );
endmodule
