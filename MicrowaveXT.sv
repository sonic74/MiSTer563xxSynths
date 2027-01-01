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
assign {UART_RTS, UART_DTR} = '1;
assign {SD_SCK, SD_MOSI, SD_CS} = 'Z;
assign {SDRAM_DQ, SDRAM_A, SDRAM_BA, SDRAM_CLK, SDRAM_CKE, SDRAM_DQML, SDRAM_DQMH, SDRAM_nWE, SDRAM_nCAS, SDRAM_nRAS, SDRAM_nCS} = 'Z;
assign VGA_SL = 0;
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
	"FC0,BINROM,Firmware;",
	"FC1,BIN,Firmware 2nd file;",
	"-;",
	"SC0,SAV,My sounds;",
	"R[11],Save sound;",
	"R[12],Demo song on/off;",
	"-;",
	"O[3],Mode,Single,Multi;",
	"T[1],Next program/multi;",
	"T[2],Previous program/multi;",
	"T[4],Next bank;",
	"O[8:5],Program change channel,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16;",
	"O[10:9],Knobs,Direct,No jump,Relative 1/127,Relative 65/63;",
	"O[14],User port,Off,MIDI in/out;",
	"O[13],Video,31 kHz (VGA/HDMI),15 kHz interlaced;",
	"-;",
	"R[0],Reset;",
	"J1,Next program,Previous program,Program +10,Program -10,Next bank,Save sound;",
	"jn,A,B,X,Y,Start,Select;",
	"V,v",`BUILD_DATE
};

wire clk_sys, pll_locked;
pll pll (.refclk(CLK_50M), .rst(1'b0), .outclk_0(clk_sys), .locked(pll_locked));

wire [127:0] status;
// MIDI at the user port, pins as in other cores (Atari ST, Minimig, ao486): in = USER_IN[0] (D+), out = USER_OUT[1] (D-). Off: all pins released
wire up_midi = status[14];
assign USER_OUT = {5'h1f, up_midi ? UART_TXD : 1'b1, 1'b1};
wire up_rx = USER_IN[0] | ~up_midi;
wire   [1:0] buttons;
wire  [31:0] joystick_0;
wire  [10:0] ps2_key;
wire         ioctl_download, ioctl_wr, ioctl_wait;
wire  [26:0] ioctl_addr;
wire   [7:0] ioctl_dout;
wire  [15:0] ioctl_index;
wire        img_mounted, img_readonly, sd_rd, sd_wr, sd_ack, sd_buff_wr;
wire [63:0] img_size;
wire [31:0] sd_lba;
wire [13:0] sd_buff_addr;
wire  [7:0] sd_buff_dout, sd_buff_din;
hps_io #(.CONF_STR(CONF_STR)) hps_io (
	.img_mounted, .img_readonly, .img_size, .sd_lba('{sd_lba}), .sd_blk_cnt('{6'd0}), .sd_rd, .sd_wr, .sd_ack, .sd_buff_addr, .sd_buff_dout, .sd_buff_din('{sd_buff_din}), .sd_buff_wr,
	.clk_sys(clk_sys), .HPS_BUS(HPS_BUS), .EXT_BUS(), .gamma_bus(),
	.buttons(buttons), .joystick_0(joystick_0), .ps2_key(ps2_key), .status(status), .status_menumask(16'd0),
	.ioctl_download(ioctl_download), .ioctl_index(ioctl_index), .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout), .ioctl_wait(ioctl_wait)
);

wire rom_loading, rom_loaded, rom_bad, rom_need2, fl_hold;
reg [1:0] rst_s;
always @(posedge clk_sys) rst_s <= {rst_s[0], RESET | status[0] | buttons[1] | ~pll_locked};
reg core_rst;
always @(posedge clk_sys) core_rst <= rst_s[1] | rom_loading | ~rom_loaded | fl_hold;

wire        rom_req, rom_ack;
wire [17:1] rom_addr;
wire [31:0] rom_data, rom_fdata;
wire [17:1] rom_faddr;
wire        rom_two, rom_prog, rom_hit, rom_hit2, rom_take, rom_take2;
assign DDRAM_CLK = clk_sys;
wire        flw_req, flw_word, flw_ack, m_req, m_we, m_ack;
wire [15:0] flw_data;
wire [17:3] m_addr;
wire  [7:0] m_be;
wire [63:0] m_wd, m_rd;
mw_rom mw_rom (
	.clk(clk_sys), .reset(~pll_locked),
	.ioctl_download, .ioctl_wr, .ioctl_index, .ioctl_addr, .ioctl_dout, .ioctl_wait,
	.loading(rom_loading), .loaded(rom_loaded), .bad(rom_bad), .need2(rom_need2),
	.req(rom_req), .addr(rom_addr), .ack(rom_ack), .data(rom_data),
	.prog(rom_prog), .two(rom_two), .faddr(rom_faddr), .hit(rom_hit), .hit2(rom_hit2), .fdata(rom_fdata), .take(rom_take), .take2(rom_take2),
	.m_req, .m_we, .m_addr, .m_be, .m_wd, .m_rd, .m_ack,
	.DDRAM_BUSY(ra_busy), .DDRAM_BURSTCNT(), .DDRAM_ADDR(ra_addr), .DDRAM_DOUT, .DDRAM_DOUT_READY(ra_valid), .DDRAM_RD(ra_rd), .DDRAM_DIN(ra_din), .DDRAM_BE(ra_be), .DDRAM_WE(ra_we)
);
// DDR3: firmware at $30000000, effects memory of the DSP at $30100000
wire        ra_rd, ra_we, ra_busy, ra_valid, fx_rd, fx_we, fx_busy, fx_valid;
wire [28:0] ra_addr;
wire [63:0] ra_din, fx_din;
wire  [7:0] ra_be, fx_be;
wire [16:1] fx_addr;
wire        wv_we, rs_we, lv_we; wire [1:0] lv_c; wire [16:0] wv_a; wire [7:0] wv_d; wire [4:0] rs_k; wire [8:0] rs_w; wire [3:0] lv_n;      // what the voices play, for the picture
mw_ddr_mux mw_ddr_mux (
	.clk(clk_sys), .a_rd(ra_rd), .a_we(ra_we), .a_addr(ra_addr), .a_din(ra_din), .a_be(ra_be), .a_busy(ra_busy), .a_valid(ra_valid),
	.b_rd(fx_rd), .b_we(fx_we), .b_addr({4'b0011, 7'd0, 2'b10, fx_addr}), .b_din(fx_din), .b_be(fx_be), .b_busy(fx_busy), .b_valid(fx_valid),
	.DDRAM_BUSY, .DDRAM_BURSTCNT, .DDRAM_ADDR, .DDRAM_DOUT_READY, .DDRAM_RD, .DDRAM_DIN, .DDRAM_BE, .DDRAM_WE
);

// flash with the sounds, and its copy on the SD card
wire        ev_loaded, ev_new, ev_saved, ev_bad, ev_nofile, ev_error, ev_multi, ev_fail, ev_sent, fl_pending, save_req;
mw_flash #(.CLK_HZ(72_000_000)) mw_flash (
	.clk(clk_sys), .reset(~pll_locked), .rom_loaded, .hold(fl_hold),
	.w_req(flw_req), .w_word(flw_word), .w_addr(rom_addr), .w_data(flw_data), .w_ack(flw_ack),
	.m_req, .m_we, .m_addr, .m_be, .m_wd, .m_rd, .m_ack,
	.img_mounted, .img_readonly, .img_size, .sd_lba, .sd_rd, .sd_wr, .sd_ack, .sd_buff_addr(sd_buff_addr[8:0]), .sd_buff_dout, .sd_buff_din, .sd_buff_wr,
	.ev_loaded, .ev_new, .ev_saved, .ev_bad, .ev_nofile, .ev_error, .pending(fl_pending)
);
// message on the screen, 4 seconds
reg  [3:0] msg = 0;
reg [28:0] msg_t = 0;
always @(posedge clk_sys) begin
	if (msg_t != 0) msg_t <= msg_t - 1'd1; else msg <= 0;
	if (ev_saved | ev_nofile | ev_error | ev_bad | ev_loaded | ev_new | ev_multi | ev_fail | save_req) begin
		msg_t <= 29'd288_000_000;
		msg <= ev_error ? 4'd3 : ev_nofile ? 4'd2 : ev_bad ? 4'd4 : ev_saved ? 4'd1 : ev_new ? 4'd6 : ev_loaded ? 4'd5 : ev_multi ? 4'd7 : ev_fail ? 4'd8 : 4'd9;
	end
end

// MIDI
wire       rx_valid, tx_valid;
wire [7:0] rx_data, tx_data;
wire       u_valid;
wire [7:0] u_data;
wire [7:0] ud [2];
wire [1:0] uv;
uart_rx #(.CLK_HZ(72_000_000)) uart_usb (.clk(clk_sys), .rst(core_rst), .rx(UART_RXD), .data(ud[0]), .valid(uv[0]));
uart_rx #(.CLK_HZ(72_000_000)) uart_port (.clk(clk_sys), .rst(core_rst), .rx(up_rx), .data(ud[1]), .valid(uv[1]));
midi_merge2 #(.CLK_HZ(72_000_000)) midi_in (.clk(clk_sys), .rst(core_rst), .in_valid(uv), .in_data(ud), .out_valid(u_valid), .out_data(u_data));

// sound selection: gamepad, keyboard (arrows, page up/down, B) and OSD become bank select + program change, in multi mode turns of the dial; the mode from the OSD is sent
// as a mode dump when it changes and once after the firmware has started
reg [4:1] trg;
reg       trg11;
always @(posedge clk_sys) trg11 <= status[11];
always @(posedge clk_sys) trg <= status[4:1];
wire       step_valid, bank_btn;
wire [7:0] step;
prog_buttons #(.CLK_HZ(72_000_000)) prog_buttons (
	.clk(clk_sys), .rst(core_rst), .joy(joystick_0), .ps2_key(ps2_key),
	.osd_next(status[1] & ~trg[1]), .osd_prev(status[2] & ~trg[2]), .step_valid(step_valid), .step(step), .bank_next(bank_btn),
	.osd_save(status[11] & ~trg11), .save_req
);
reg        mode_q;
reg [28:0] boot_t;
reg        mode_send;
always @(posedge clk_sys) begin
	mode_send <= 1'b0;
	mode_q <= status[3];
	if (mode_q != status[3]) mode_send <= 1'b1;
	if (core_rst) boot_t <= 29'd0;
	else if (boot_t != 29'h1fffffff) begin boot_t <= boot_t + 1'd1; if (boot_t == 29'd288_000_000) mode_send <= 1'b1; end   // 4 s
end
wire       mo_valid;
wire [7:0] mo_data;
wire [55:0] lcd_loc;
// demo song of the firmware: OSD, key D
wire [31:0] lcd_demo;
wire  [6:0] demo_btn;
wire  [7:0] demo_dial, enc_taken;
wire        demo_on, demo_single, demo_multi, demo_prog;
reg         trg12, kd, kd_q, ktg;
always @(posedge clk_sys) begin
	trg12 <= status[12]; ktg <= ps2_key[10]; kd_q <= kd;
	if (ktg != ps2_key[10] && ps2_key[7:0] == 8'h23) kd <= ps2_key[9];
	if (core_rst) kd <= 1'b0;
end
// front panel on the keyboard: Shift, U, F1-F5, O, F, G, dials 1-5 / Q W E R T
reg         pn_off;
wire [39:0] lcd_title;
wire  [9:0] pn_btn;
wire  [7:0] pn_enc [4];
wire        pn_prog, pn_turn_valid;
wire  [7:0] pn_turn;
always @(posedge clk_sys) pn_off <= core_rst | demo_on | OSD_STATUS;
mw_panel #(.CLK_HZ(72_000_000)) mw_panel (
	.clk(clk_sys), .off(pn_off), .ps2_key(ps2_key), .buttons(pn_btn), .enc(pn_enc), .enc_taken(enc_taken[3:0]),
	.step_valid(step_valid), .step(step), .multi_mode(status[3]), .title(lcd_title), .prog_valid(pn_prog), .turn_valid(pn_turn_valid), .turn(pn_turn)
);
wire user_bank = bank_btn | (status[4] & ~trg[4]);
mw_demo #(.CLK_HZ(72_000_000)) mw_demo (
	.clk(clk_sys), .rst(core_rst), .ready(boot_t == 29'h1fffffff), .toggle((status[12] & ~trg12) | (kd & ~kd_q)), .other(step_valid | user_bank | mode_send),
	.multi_mode(status[3]), .turn_valid(pn_turn_valid), .turn(pn_turn), .lcd(lcd_demo), .on(demo_on), .buttons(demo_btn), .dial(demo_dial), .dial_taken(enc_taken[4]),
	.single(demo_single), .multi(demo_multi), .prog(demo_prog)
);
mw_midi #(.CLK_HZ(72_000_000)) mw_midi (
	.clk(clk_sys), .rst(core_rst), .in_valid(u_valid), .in_data(u_data), .fw_valid(rx_valid), .fw_data(rx_data),
	.fw_tx_valid(tx_valid), .fw_tx_data(tx_data), .out_valid(mo_valid), .out_data(mo_data),
	.step_valid(pn_prog | demo_prog), .step(pn_prog ? step : 8'd0), .bank_next(user_bank & ~status[3]), .single((mode_send & ~status[3]) | demo_single), .multi((mode_send & status[3]) | demo_multi),
	.channel(status[8:5]), .knob_mode(status[10:9]),
	.save(save_req), .multi_mode(status[3] | demo_on), .lcd_loc, .ev_multi, .ev_fail, .ev_sent
);
mw_uart_tx #(.CLK_HZ(72_000_000)) midi_out (.clk(clk_sys), .rst(core_rst), .valid(mo_valid), .data(mo_data), .tx(UART_TXD));

wire  [6:0] lcd_ra;
wire  [7:0] lcd_rd;
wire [31:0] leds;
wire [95:0] audio4;
wire        audio_strobe;
wire  [7:0] enc [8];
assign enc = '{pn_enc[0], pn_enc[1], pn_enc[2], pn_enc[3], demo_dial, 8'd0, 8'd0, 8'd0};
mw_core #(.CLK_HZ(72_000_000)) mw_core (
	.clk(clk_sys), .rst(core_rst),
	.rom_req, .rom_addr, .rom_ack, .rom_data,
	.rom_two, .rom_prog, .rom_faddr, .rom_hit, .rom_hit2, .rom_fdata, .rom_take, .rom_take2,
	.flw_req, .flw_word, .flw_data, .flw_ack, .lcd_loc,
	.midi_rx_valid(rx_valid), .midi_rx_data(rx_data), .midi_tx_valid(tx_valid), .midi_tx_data(tx_data),
	.buttons({3'd0, demo_btn} | pn_btn), .enc(enc), .enc_taken(enc_taken), .lcd_title, .lcd_demo, .lcd_ra, .lcd_rd, .leds, .lcd_changed(),
	.audio4, .audio_strobe,
	.wv_we, .wv_a, .wv_d, .rs_we, .rs_k, .rs_w, .lv_we, .lv_n, .lv_c,
	.fx_busy, .fx_rd, .fx_we, .fx_addr, .fx_din, .fx_be, .fx_dout(DDRAM_DOUT), .fx_valid,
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
reg [15:0] scope_l, scope_r;
reg        scope_stb;
always @(posedge clk_sys) begin scope_stb <= audio_strobe; scope_l <= audio4[23:8]; scope_r <= audio4[71:56]; end
mw_video mw_video (
	.clk(clk_sys), .il(status[13]), .ce_pix(CE_PIXEL), .hs(VGA_HS), .vs(VGA_VS), .de(VGA_DE), .f1(VGA_F1), .r(VGA_R), .g(VGA_G), .b(VGA_B),
	.lcd_ra, .lcd_rd, .leds, .shift(pn_btn[0]), .panel_off(demo_on), .rom_bad, .rom_loaded, .rom_need2, .msg, .strobe(scope_stb), .l(scope_l), .r_in(scope_r),
	.wv_we, .wv_a, .wv_d, .rs_we, .rs_k, .rs_w, .lv_we, .lv_n, .lv_c, .multi(status[3] | demo_on)
);
// on: loading, or sounds that are not on the SD card yet; MIDI flashes on top
midi_led midi_led (.clk(clk_sys), .valid(rx_valid), .data(rx_data), .base(ioctl_download | fl_pending), .led(LED_USER));
endmodule
