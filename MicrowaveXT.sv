//============================================================================
//  Waldorf Microwave II / XT for MiSTer
//
//  Runs the original firmware (OS 2.33) on a CPU32 (68331) and a DSP56303.
//  MIDI comes from Linux through the UART (OSD: UART mode MIDI, 31250 baud).
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 3 of the License, or (at your option)
//  any later version.
//============================================================================
module emu
(
	`include "sys/emu_ports.vh"
);
assign ADC_BUS  = 'Z;
assign USER_OUT = '1;
assign {UART_RTS, UART_DTR} = '1;
assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
assign {SDRAM_DQ, SDRAM_A, SDRAM_BA, SDRAM_CLK, SDRAM_CKE, SDRAM_DQML, SDRAM_DQMH, SDRAM_nWE, SDRAM_nCAS, SDRAM_nRAS, SDRAM_nCS} = 'Z;
assign VGA_SL = 0;
assign VGA_F1 = 0;
assign VGA_SCALER = 0;
assign VGA_DISABLE = 0;
assign HDMI_FREEZE = 0;
assign HDMI_BLACKOUT = 0;
assign HDMI_BOB_DEINT = 0;
assign LED_DISK = 0;
assign LED_POWER = 0;
assign BUTTONS = 0;
assign VIDEO_ARX = 13'd4;
assign VIDEO_ARY = 13'd3;

`include "build_id.v"
localparam CONF_STR = {
	"MicrowaveXT;UART31250,MIDI;",
	"-;",
	"F1,ROM,Load firmware;",
	"-;",
	"R[0],Reset;",
	"V,v",`BUILD_DATE
};

wire clk_sys, pll_locked;
pll pll (.refclk(CLK_50M), .rst(1'b0), .outclk_0(clk_sys), .locked(pll_locked));

wire [127:0] status;
wire   [1:0] buttons;
wire         ioctl_download, ioctl_wr, ioctl_wait;
wire  [26:0] ioctl_addr;
wire   [7:0] ioctl_dout;
wire  [15:0] ioctl_index;
hps_io #(.CONF_STR(CONF_STR)) hps_io (
	.clk_sys(clk_sys), .HPS_BUS(HPS_BUS), .EXT_BUS(), .gamma_bus(),
	.buttons(buttons), .status(status), .status_menumask(16'd0),
	.ioctl_download(ioctl_download), .ioctl_index(ioctl_index), .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout), .ioctl_wait(ioctl_wait)
);

wire rom_loading, rom_loaded, rom_bad;
reg [1:0] rst_s;
always @(posedge clk_sys) rst_s <= {rst_s[0], RESET | status[0] | buttons[1] | ~pll_locked};
reg core_rst;
always @(posedge clk_sys) core_rst <= rst_s[1] | rom_loading | ~rom_loaded;

wire        rom_req, rom_ack;
wire [17:1] rom_addr;
wire [15:0] rom_data;
assign DDRAM_CLK = clk_sys;
mw_rom mw_rom (
	.clk(clk_sys), .reset(~pll_locked),
	.ioctl_download, .ioctl_wr, .ioctl_index, .ioctl_addr, .ioctl_dout, .ioctl_wait,
	.loading(rom_loading), .loaded(rom_loaded), .bad(rom_bad),
	.req(rom_req), .addr(rom_addr), .ack(rom_ack), .data(rom_data),
	.DDRAM_BUSY, .DDRAM_BURSTCNT, .DDRAM_ADDR, .DDRAM_DOUT, .DDRAM_DOUT_READY, .DDRAM_RD, .DDRAM_DIN, .DDRAM_BE, .DDRAM_WE
);

// MIDI
wire       rx_valid, tx_valid;
wire [7:0] rx_data, tx_data;
uart_rx #(.CLK_HZ(72_000_000)) midi_in (.clk(clk_sys), .rst(core_rst), .rx(UART_RXD), .data(rx_data), .valid(rx_valid));
mw_uart_tx #(.CLK_HZ(72_000_000)) midi_out (.clk(clk_sys), .rst(core_rst), .valid(tx_valid), .data(tx_data), .tx(UART_TXD));

wire  [6:0] lcd_ra;
wire  [7:0] lcd_rd;
wire [31:0] leds;
wire [95:0] audio4;
wire        audio_strobe;
wire  [7:0] enc [8];
assign enc = '{8{8'd0}};
mw_core #(.CLK_HZ(72_000_000)) mw_core (
	.clk(clk_sys), .rst(core_rst),
	.rom_req, .rom_addr, .rom_ack, .rom_data,
	.midi_rx_valid(rx_valid), .midi_rx_data(rx_data), .midi_tx_valid(tx_valid), .midi_tx_data(tx_data),
	.buttons(7'd0), .enc(enc), .enc_taken(), .lcd_ra, .lcd_rd, .leds, .lcd_changed(),
	.audio4, .audio_strobe,
	.dbg_insn(), .dbg_pc(), .dbg_bad(), .dbg_dsp_unimpl()
);

// audio: the main output (ESSI0 TX0, slot 0 = left, slot 1 = right), 40 kHz, 8x oversampled for MiSTer's 48 kHz conversion
wire signed [15:0] up_l, up_r;
interp8 #(.PHASE(225), .DIV(14)) interp8 (.clk(clk_sys), .rst(core_rst), .strobe(audio_strobe), .in_l(audio4[23:0]), .in_r(audio4[71:48]), .out_l(up_l), .out_r(up_r));
assign AUDIO_L = up_l;
assign AUDIO_R = up_r;
assign AUDIO_S = 1;
assign AUDIO_MIX = 0;

assign CLK_VIDEO = clk_sys;
mw_video mw_video (
	.clk(clk_sys), .ce_pix(CE_PIXEL), .hs(VGA_HS), .vs(VGA_VS), .de(VGA_DE), .r(VGA_R), .g(VGA_G), .b(VGA_B),
	.lcd_ra, .lcd_rd, .leds, .midi(rx_valid), .rom_bad, .rom_loaded
);
assign LED_USER = rx_valid | ioctl_download;
endmodule
