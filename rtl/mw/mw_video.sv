// Screen of the Microwave core, 640x480 at about 60 Hz (progressive or interlaced, see vid_timing.sv): the 2 x 40 character LCD of the front panel (5x8 dots, HD44780 font),
// the MIDI LED left of it, the other LEDs and a level meter below, oscilloscope, spectrum and the wavetables being played, a message line (saving). Background red: wrong firmware file, dark yellow: no firmware.
module mw_video (
	input  logic        clk,                      // 72 MHz
	input  logic        il,                       // interlaced 15 kHz
	output logic        ce_pix,
	output logic        hs, vs, de, f1,
	output logic [7:0]  r, g, b,
	output logic [6:0]  lcd_ra,
	input  logic [7:0]  lcd_rd,
	input  logic [31:0] leds,
	input  logic        rom_bad, rom_loaded, rom_need2,
	input  logic [3:0]  msg,                      // 0 = none, else see msg_text
	input  logic        strobe,                   // audio, 40 kHz
	input  logic [15:0] l, r_in,
	input  logic        wv_we, input logic [16:0] wv_a, input logic [7:0] wv_d,        // for the wavetables, see mw_table_view
	input  logic        rs_we, input logic [4:0]  rs_k, input logic [8:0] rs_w,
	input  logic        lv_we, input logic [3:0]  lv_n, input logic [1:0] lv_c,
	input  logic        multi                                                         // multi mode: two tables
);
	logic [9:0] h, v; logic hs_c, vs_c, de_c, frame_end;
	vid_timing timing (.clk, .il, .ce_pix, .h, .v, .hs(hs_c), .vs(vs_c), .de(de_c), .f1, .frame_end);
	logic scope_on; logic [23:0] scope_rgb;
	scope_view #(.FS40K(1'b1), .HALF(1'b1)) scope (.clk, .ce_pix, .h, .v, .frame_end, .strobe, .l(l), .r(r_in), .on(scope_on), .rgb(scope_rgb));
	logic tab_on; logic [23:0] tab_rgb;
	mw_table_view tables (.clk, .wv_we, .wv_a, .wv_d, .rs_we, .rs_k, .rs_w, .lv_we, .lv_n, .lv_c, .multi, .h, .v, .frame_end, .on(tab_on), .rgb(tab_rgb));
	(* ramstyle = "M10K" *) logic [4:0] font [2048];     // all 256 characters: the texts of the demo song contain umlauts
	`include "lcd_font_256.svh"

	// LCD: x 80..559 (40 characters of 12 pixels: 5 dots of 2 pixels and a gap), y 26..79 (2 lines of 27: 8 dots of 3 pixels and a gap)
	localparam X0 = 10'd80, Y0 = 10'd26;
	wire in_lcd = h >= X0 && h < X0 + 10'd480 && v >= Y0 && v < Y0 + 10'd54;
	wire lcd_bg = h >= X0 - 10'd8 && h < X0 + 10'd488 && v >= Y0 - 10'd6 && v < Y0 + 10'd57;       // with a margin
	// column and pixel within the character counted along the line, dot row along the frame
	logic [5:0] col; logic [3:0] cx; logic line; logic [4:0] ry; logic [2:0] dotrow;
	always_ff @(posedge clk) if (ce_pix) begin
		if (h == X0 - 10'd1) begin col <= 6'd0; cx <= 4'd0; end
		else if (cx == 4'd11) begin cx <= 4'd0; col <= col + 6'd1; end
		else cx <= cx + 4'd1;
		if (h == 10'd0) begin                                          // from v: lines come in steps of 2 in interlace mode
			logic [9:0] dy; logic [4:0] y; logic [9:0] m;
			msgl <= v >= MY;
			dy = v - (v >= MY ? MY : Y0);
			y = 5'(dy >= 10'd27 ? dy - 10'd27 : dy);
			m = {5'd0, y} * 10'd11;                                    // y / 3 for y < 27
			line <= dy >= 10'd27; ry <= y; dotrow <= 3'(m[9:5]);
		end
	end
	// message line below the spectrum: 40 characters in the grid of the LCD, y 453..476
	localparam MY = 10'd453;
	logic msgl; logic [319:0] mt; logic [7:0] mch;
	logic [3:0] ms;                                                    // without firmware: what is missing
	always_ff @(posedge clk) ms <= rom_loaded ? msg : rom_bad ? 4'd11 : rom_need2 ? 4'd10 : 4'd12;
	always_comb case (ms)
		4'd1: mt = "      sound saved on the SD card        ";
		4'd2: mt = "no sound file: lost when the core ends! ";
		4'd3: mt = " SD card error, sounds are NOT saved!   ";
		4'd4: mt = " wrong sound file, it is not used       ";
		4'd5: mt = "         sound file loaded              ";
		4'd6: mt = "      new sound file prepared           ";
		4'd7: mt = "sounds are saved in single mode only    ";
		4'd8: mt = " not saved, please try again            ";
		4'd9: mt = "        saving the sound ...            ";
		4'd10: mt = " the 2nd firmware file is missing (OSD) ";
		4'd11: mt = "         wrong firmware file            ";
		4'd12: mt = "   no firmware, choose it in the OSD    ";
		default: mt = {40{8'h20}};
	endcase
	assign mch = 8'(mt >> {6'd39 - col, 3'd0});
	wire in_msg = ms != 4'd0 && h >= X0 && h < X0 + 10'd480 && v >= MY && v < MY + 10'd24;
	assign lcd_ra = {line ? 7'd40 : 7'd0} + {1'b0, col};
	// pipeline: character (this clock), font row (next), pixel
	logic [2:0] dr1; logic [3:0] cx1, cx2; logic in1, in2, vis1, vis2;
	logic [4:0] fq;
	always_ff @(posedge clk) if (ce_pix) begin
		dr1 <= dotrow; cx1 <= cx; in1 <= in_lcd || in_msg; vis1 <= ry < 5'd24;
		fq <= font[{msgl ? mch : lcd_rd, dr1}]; cx2 <= cx1; in2 <= in1; vis2 <= vis1;
	end
	// note: fq is looked up with the character of the previous clock (two pixel delay, the grid is shifted by two pixels)
	wire dot = in2 && vis2 && cx2 < 4'd10 && fq[4 - cx2[3:1]];

	// LEDs of the front panel: MIDI (0, green) left of the LCD, the others as squares of 10 pixels every 15 pixels from x 80, y 93:
	// oscillator, filter, modulation, multi, utility, play page; Osc 2 Sync, Glide; envelope dials: Filter/Amplifier, Wave 1-4, Wave 5-8, Free
	logic [4:0] ledn; logic [3:0] lx15;
	always_ff @(posedge clk) if (ce_pix) begin
		if (h == X0 - 10'd1) begin ledn <= 5'd1; lx15 <= 4'd0; end
		else if (lx15 == 4'd14) begin lx15 <= 4'd0; ledn <= ledn + 5'd1; end
		else lx15 <= lx15 + 4'd1;
	end
	wire in_led  = v >= 10'd93 && v < 10'd103 && h >= X0 && h < X0 + 10'd180 && lx15 < 4'd10;
	logic lit;
	always_comb case (ledn)
		5'd1: lit = leds[1]; 5'd2: lit = leds[2]; 5'd3: lit = leds[3]; 5'd4: lit = leds[8]; 5'd5: lit = leds[9]; 5'd6: lit = leds[10];
		5'd7: lit = leds[4]; 5'd8: lit = leds[11];
		5'd9: lit = leds[12]; 5'd10: lit = leds[16]; 5'd11: lit = leds[17]; default: lit = leds[18];
	endcase
	wire in_midi = v >= 10'd46 && v < 10'd60 && h >= 10'd44 && h < 10'd58;

	// level meter right of the LEDs: peaks, falling once per frame, 256 pixels
	logic [15:0] pl, pr;
	wire  [15:0] al = l[15] ? ~l : l, ar = r_in[15] ? ~r_in : r_in;
	always_ff @(posedge clk) begin
		if (frame_end) begin pl <= pl - (pl >> 4) - (pl != 0); pr <= pr - (pr >> 4) - (pr != 0); end
		if (strobe) begin if (al > pl) pl <= al; if (ar > pr) pr <= ar; end
	end
	initial begin pl = 16'd0; pr = 16'd0; end
	localparam MX = 10'd304;
	wire in_ml = v >= 10'd91 && v < 10'd97, in_mr = v >= 10'd99 && v < 10'd105;
	wire in_m  = (in_ml || in_mr) && h >= MX && h < MX + 10'd256;
	wire m_on  = h < MX + {2'd0, in_ml ? pl[14:7] : pr[14:7]};

	always_ff @(posedge clk) if (ce_pix) begin
		hs <= hs_c; vs <= vs_c; de <= de_c;
		{r, g, b} <= !rom_loaded ? (rom_bad ? 24'h600000 : 24'h303000) : 24'h101018;
		if (lcd_bg) {r, g, b} <= dot ? 24'h102010 : 24'h80c040;
		if (in_led) {r, g, b} <= lit ? 24'hff3020 : 24'h301010;
		if (in_midi) {r, g, b} <= leds[0] ? 24'h30f040 : 24'h103010;
		if (in_m) {r, g, b} <= !m_on ? 24'h202028 : h >= MX + 10'd225 ? 24'hff4000 : 24'h20c040;
		if (scope_on) {r, g, b} <= scope_rgb;
		if (tab_on) {r, g, b} <= tab_rgb;
		if (in_msg && dot) {r, g, b} <= 24'hd0d8f0;
		if (!de_c) {r, g, b} <= 24'd0;
	end
endmodule
