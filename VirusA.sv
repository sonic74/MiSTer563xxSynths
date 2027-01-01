//============================================================================
//  Virus A for MiSTer
//
//  Runs the original operating system on a DSP56303 implementation.
//  MIDI comes from Linux through the UART (OSD: UART mode MIDI, 31250 baud).
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 2 of the License, or (at your option)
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
	"VirusA;UART31250,MIDI;",
	"-;",
	"F2,MIDSYX,Load sounds;",
	"FC0,ROMMID,Firmware;",
	"FC1,MID,Firmware 2nd file;",
	"-;",
	"O[15],Play mode,Single,Multi;",
	"SC0,SYX,My sound bank;",
	"SC1,SYX,My multi bank;",
	"R[8],Save sound/multi;",
	"O[21:17],Edit part,Off,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16;",
	"O[24:22],Edit value,Sound,Volume,MIDI channel,Low key,High key,Transpose,Detune,On/off;",
	"T[1],Next program;",
	"T[2],Previous program;",
	"O[11],MIDI out,Off,Sound changes;",
	"R[12],Send sound;",
	"R[14],Demo song on/off;",
	"O[10:9],Knobs,Direct,No jump,Relative 1/127,Relative 65/63;",
	"O[7:3],MIDI channel,Omni,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16;",
	"O[16],User port,Off,MIDI in/out;",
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
wire up_midi = status[16];
assign USER_OUT = {5'h1f, up_midi ? UART_TXD : 1'b1, 1'b1};
wire up_rx = USER_IN[0] | ~up_midi;
wire   [1:0] buttons;
wire  [31:0] joystick_0;
wire  [10:0] ps2_key;
wire         ioctl_download, ioctl_wr, ioctl_wait;
wire  [26:0] ioctl_addr;
wire   [7:0] ioctl_dout;
wire  [15:0] ioctl_index;
wire        img_readonly, sd_buff_wr;
wire  [1:0] img_mounted, sd_rd, sd_wr, sd_ack;        // 0 sounds, 1 multis
wire [63:0] img_size;
wire [31:0] sd_lba [2];
wire [13:0] sd_buff_addr;
wire  [7:0] sd_buff_dout;
wire  [7:0] sd_buff_din [2];
hps_io #(.CONF_STR(CONF_STR), .VDNUM(2)) hps_io (
	.img_mounted, .img_readonly, .img_size, .sd_lba, .sd_blk_cnt('{6'd0, 6'd0}), .sd_rd, .sd_wr, .sd_ack, .sd_buff_addr, .sd_buff_dout, .sd_buff_din, .sd_buff_wr,
	.clk_sys(clk_sys), .HPS_BUS(HPS_BUS), .EXT_BUS(), .gamma_bus(),
	.buttons(buttons), .joystick_0(joystick_0), .ps2_key(ps2_key), .status(status), .status_menumask(16'd0),
	.ioctl_download(ioctl_download), .ioctl_index(ioctl_index), .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout), .ioctl_wait(ioctl_wait)
);

wire        rom_loaded, rom_loading, user_loaded, user_failed, mid_bad, mid_need2;
wire [10:0] user_count;
reg [1:0] rst_s;
always @(posedge clk_sys) rst_s <= {rst_s[0], RESET | status[0] | buttons[1] | ~pll_locked};
reg core_rst;
always @(posedge clk_sys) core_rst <= rst_s[1] | rom_loading | ~rom_loaded;

wire        rom_req, rom_ack, sx_req, sx_ack;
wire [19:0] sx_addr;
wire  [7:0] sx_data;
wire [17:0] rom_addr;
wire [23:0] rom_data;
assign DDRAM_CLK = clk_sys;
wire        bk_wr, bk_wait, eb_wr, save_req, save, save_new, bank_busy, save_copied, save_done, save_done_new, bank_ok, bank_bad;
wire [19:0] bk_addr;
wire  [7:0] bk_data, eb_addr, eb_data, my_count;
wire  [6:0] save_slot, saved_slot;
wire  [7:0] eb_raddr;
wire  [7:0] eb_q;
reg   [1:0] knob_mode;
always @(posedge clk_sys) knob_mode <= status[10:9];
wire  [2:0] save_result;
wire [15:0] save_digits;
sound_bank sound_bank (
	.clk(clk_sys), .reset(~pll_locked), .eb_wr, .eb_addr, .eb_data, .eb_raddr, .eb_q, .save, .save_new, .save_slot, .busy(bank_busy), .copied(save_copied),
	.done(save_done), .result(save_result), .done_new(save_done_new), .slot(saved_slot), .digits(save_digits), .count(my_count), .file_ok(bank_ok), .file_bad(bank_bad),
	.mem_wr(sk_wr), .mem_addr(sk_addr), .mem_data(sk_data), .mem_wait(bk_wait),
	.img_mounted(img_mounted[0]), .img_readonly, .img_size, .sd_lba(sd_lba[0]), .sd_rd(sd_rd[0]), .sd_wr(sd_wr[0]), .sd_ack(sd_ack[0]), .sd_buff_addr(sd_buff_addr[8:0]), .sd_buff_dout, .sd_buff_din(sd_buff_din[0]), .sd_buff_wr
);
wire        sk_wr, mk_wr, mb_wr, msave, msave_new, mbank_busy, msave_copied, msave_done, msave_done_new, mbank_ok, mbank_bad, medited, ed_on;
wire [19:0] sk_addr, mk_addr;
wire  [7:0] sk_data, mk_data, mb_addr, mb_data, mb_raddr, mb_q, mmy_count;
wire  [6:0] msave_slot, msaved_slot, ed_cur;
wire  [2:0] msave_result;
wire [15:0] msave_digits;
wire [10:0] ed_no;
wire [79:0] ed_name;
assign bk_wr = sk_wr | mk_wr;
assign bk_addr = sk_wr ? sk_addr : mk_addr;
assign bk_data = sk_wr ? sk_data : mk_data;
sound_bank #(.DTYPE(8'h11), .NM(9'd11), .BASE(18'h3d000), .STRIDE(8'd86)) multi_bank (
	.clk(clk_sys), .reset(~pll_locked), .eb_wr(mb_wr), .eb_addr(mb_addr), .eb_data(mb_data), .eb_raddr(mb_raddr), .eb_q(mb_q), .save(msave), .save_new(msave_new), .save_slot(msave_slot), .busy(mbank_busy), .copied(msave_copied),
	.done(msave_done), .result(msave_result), .done_new(msave_done_new), .slot(msaved_slot), .digits(msave_digits), .count(mmy_count), .file_ok(mbank_ok), .file_bad(mbank_bad),
	.mem_wr(mk_wr), .mem_addr(mk_addr), .mem_data(mk_data), .mem_wait(bk_wait | bank_busy),        // the sound bank first: never both in one clock
	.img_mounted(img_mounted[1]), .img_readonly, .img_size, .sd_lba(sd_lba[1]), .sd_rd(sd_rd[1]), .sd_wr(sd_wr[1]), .sd_ack(sd_ack[1]), .sd_buff_addr(sd_buff_addr[8:0]), .sd_buff_dout, .sd_buff_din(sd_buff_din[1]), .sd_buff_wr
);
file_store file_store (
	.clk(clk_sys), .reset(~pll_locked),
	.ioctl_download, .ioctl_wr, .ioctl_index, .ioctl_addr, .ioctl_dout, .ioctl_wait,
	.rom_loading, .rom_loaded, .mid_bad, .mid_need2, .user_count, .user_loaded, .user_failed,
	.bk_wr, .bk_addr, .bk_data, .bk_wait, .sx_req, .sx_addr, .sx_data, .sx_ack,
	.req(rom_req), .addr(rom_addr), .ack(rom_ack), .data(rom_data),
	.DDRAM_BUSY, .DDRAM_BURSTCNT, .DDRAM_ADDR, .DDRAM_DOUT, .DDRAM_DOUT_READY, .DDRAM_RD, .DDRAM_DIN, .DDRAM_BE, .DDRAM_WE
);

// MiSTer sets the bit of a "T" menu item and clears it again right away: use the rising edge only
reg [12:1] trg;
always @(posedge clk_sys) trg <= status[12:1];
wire        cc_valid;
wire  [6:0] cc_num, cc_val;
wire        step_valid, bank_next;
wire  [7:0] step;
prog_buttons #(.CLK_HZ(72000000)) prog_buttons (
	.clk(clk_sys), .rst(core_rst), .joy(joystick_0), .ps2_key(ps2_key),
	.osd_next(status[1] & ~trg[1]), .osd_prev(status[2] & ~trg[2]), .step_valid(step_valid), .step(step), .bank_next(bank_next),
	.osd_save(status[8] & ~trg[8]), .save_req
);
wire [23:0] al, ar;
wire        strobe, running, rom_bad, midi_act, edited;
wire [10:0] program_no;
wire  [7:0] program_ver;
wire [79:0] program_name;
wire        multi;
wire  [7:0] multi_no;
reg   [4:0] edit_part;
reg   [2:0] edit_val;
always @(posedge clk_sys) begin edit_part <= status[21:17]; edit_val <= status[24:22]; end
wire [127:0] ed_txt;
multi_view multi_view (.clk(clk_sys), .sel(edit_val), .no(ed_no), .name(ed_name), .cur(ed_cur), .txt(ed_txt));
wire [15:0] ed_tag = (edit_part >= 5'd10) ? {8'h31, 8'h30 + 8'(edit_part - 5'd10)} : {8'h20, 8'h30 + 8'(edit_part)};
// demo song: OSD, key D
reg  demo_req, trg14, kd, kd_q, ktg;
always @(posedge clk_sys) begin
	trg14 <= status[14]; ktg <= ps2_key[10]; kd_q <= kd;
	if (ktg != ps2_key[10] && ps2_key[7:0] == 8'h23) kd <= ps2_key[9];
	demo_req <= (status[14] & ~trg14) | (kd & ~kd_q);
	if (core_rst) begin kd <= 1'b0; demo_req <= 1'b0; end
end
wire        demo_on, t_sx, t_sy, t_rd;                // stores and loads of the DSP, for the filter curve
wire [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra;
virus_core #(.CLK_HZ(72000000)) virus_core (
	.clk(clk_sys), .rst(core_rst),
	.rom_req, .rom_addr, .rom_ack, .rom_data, .sx_req, .sx_addr, .sx_data, .sx_ack,
	.midi_rx(UART_RXD), .midi_rx2(up_rx), .midi_channel(status[7:3]),
	.step_valid, .step, .bank_next, .user_count, .user_loaded,
	.eb_wr, .eb_addr, .eb_data, .eb_raddr, .eb_q, .midi_out(status[11]), .send_req(status[12] & ~trg[12]), .midi_tx(UART_TXD), .knob_mode, .save_req, .demo_req, .demo(demo_on), .multi_mode(status[15]), .multi, .multi_no, .mb_wr, .mb_addr, .mb_data, .mb_raddr, .mb_q, .msave, .msave_new, .msave_slot, .mbank_busy, .msave_copied, .msave_done, .msave_done_new, .msave_result, .msaved_slot, .msave_digits, .mmy_count, .medited, .edit_part, .edit_val, .ed_on, .ed_no, .ed_name, .ed_cur, .save, .save_new, .save_slot, .bank_busy, .save_copied, .save_done, .save_done_new, .save_result, .saved_slot, .save_digits, .my_count, 
	.program_no, .edited, .program_name, .program_ver,
	.cc_valid, .cc_num, .cc_val, .running, .rom_bad, .midi_activity(midi_act), .audio_l(al), .audio_r(ar), .audio_strobe(strobe), .t_sx, .t_sy, .t_rd, .t_xa, .t_xd, .t_ya, .t_yd, .t_xq, .t_ra
);

reg [15:0] out_l, out_r;
always @(posedge clk_sys) begin out_l <= al[23:8]; out_r <= ar[23:8]; if (core_rst) begin out_l <= 0; out_r <= 0; end end
// 8x oversampling: MiSTer resamples to 48 kHz
wire signed [15:0] up_l, up_r;
interp8 interp8 (.clk(clk_sys), .rst(core_rst), .strobe(strobe), .in_l(al), .in_r(ar), .out_l(up_l), .out_r(up_r));
assign AUDIO_L = up_l;
assign AUDIO_R = up_r;
assign AUDIO_S = 1;
assign AUDIO_MIX = 0;

assign CLK_VIDEO = clk_sys;
// text line: name and Virus model of the sound; a short message if a file contained no sounds
reg [27:0] msg = 0;
reg [127:0] msg_text;
wire [2:0] res_any = msave_done ? msave_result : save_result;
always @(posedge clk_sys) begin
	if (msg != 0) msg <= msg - 1'd1;
	if (user_failed) begin msg <= 28'd200000000; msg_text <= "no sounds!      "; end
	if (bank_ok) begin msg <= 28'd100000000; msg_text <= "sound bank ready"; end
	if (bank_bad) begin msg <= 28'd250000000; msg_text <= "not a sound bank"; end
	if (mbank_ok) begin msg <= 28'd100000000; msg_text <= "multi bank ready"; end
	if (mbank_bad) begin msg <= 28'd250000000; msg_text <= "not a multi bank"; end
	if (save_done | msave_done) begin
		msg <= (res_any == 0) ? 28'd100000000 : 28'd200000000;
		case (res_any)
			0: msg_text <= msave_done ? "multi saved!    " : "sound saved!    ";
			1: msg_text <= "no bank selected";
			2: msg_text <= msave_done ? "not a multi bank" : "not a sound bank";
			3: msg_text <= "read only file! ";
			4: msg_text <= "bank is full!   ";
			default: msg_text <= "write error!    ";
		endcase
	end
end
wire  [15:0] model = (program_ver < 6 || program_no >= 1280) ? "  " : (program_ver == 6) ? "B " : (program_ver == 7) ? "C " : "TI";
status_video status_video (
	.clk(clk_sys), .il(status[13]), .ce_pix(CE_PIXEL), .hs(VGA_HS), .vs(VGA_VS), .de(VGA_DE), .f1(VGA_F1), .r(VGA_R), .g(VGA_G), .b(VGA_B),
	.program_no(multi ? {multi_no[7] ? 4'd10 : 4'd12, multi_no[6:0]} : program_no), .program_name, .edited(multi ? medited : edited), .model(ed_on ? ed_tag : multi ? "  " : model), .ed_on, .ed_txt, .midi_channel(multi ? 5'd0 : status[7:3]),   // bank letter M
	 .msg_on(msg != 0), .msg(msg_text), .running(running && !core_rst), .rom_bad(rom_loaded ? rom_bad : mid_bad), .rom_need2(mid_need2), .rom_loaded, .midi(midi_act), .cc_valid, .cc_num, .cc_val, .strobe, .l(out_l), .r_in(out_r),
	.multi(multi | demo_on), .t_sx, .t_sy, .t_rd, .t_xa, .t_xd, .t_ya, .t_yd, .t_xq, .t_ra
);
midi_led midi_led (.clk(clk_sys), .valid(midi_act), .data(8'd0), .base(ioctl_download), .led(LED_USER));
endmodule
