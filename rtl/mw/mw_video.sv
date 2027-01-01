// Screen of the Microwave core, 640x480 at about 60 Hz (progressive or interlaced, see vid_timing.sv): the 2 x 40 character LCD of the front panel (5x8 dots, HD44780 font),
// MIDI LED, level meter and big dial right of it, below the keys of the dials, the pages, switches and envelope dials with their LEDs (label_view), then oscilloscope, spectrum and the
// wavetables being played, in the lowest line the program keys or a message (saving). Background red: wrong firmware file, dark yellow: no firmware.
module mw_video (
	input  logic        clk,                      // 72 MHz
	input  logic        il,                       // interlaced 15 kHz
	output logic        ce_pix,
	output logic        hs, vs, de, f1,
	output logic [7:0]  r, g, b,
	output logic [6:0]  lcd_ra,
	input  logic [7:0]  lcd_rd,
	input  logic [31:0] leds,
	input  logic        shift, panel_off,         // Shift is held; the front panel does not react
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

	// LCD: x 40..519 (40 characters of 12 pixels: 5 dots of 2 pixels and a gap), y 17..70 (2 lines of 27: 8 dots of 3 pixels and a gap)
	localparam X0 = 10'd40, Y0 = 10'd17;
	wire in_lcd = h >= X0 && h < X0 + 10'd480 && v >= Y0 && v < Y0 + 10'd54;
	wire lcd_bg = h >= X0 - 10'd8 && h < X0 + 10'd488 && v >= Y0 - 10'd5 && v < Y0 + 10'd56;       // with a margin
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

	// keys, LEDs and names of the front panel in three groups, with a gap in the frame for the title
	logic lab_on; logic [23:0] lab_rgb;
	label_view #(.MW(1'b1)) labels (.clk, .h, .v, .shift, .off(panel_off), .hide(ms != 4'd0), .leds, .on(lab_on), .rgb(lab_rgb));
	wire bx1 = h >= 10'd31 && h <= 10'd608, bx2 = h >= 10'd31 && h <= 10'd204, bx3 = h >= 10'd212 && h <= 10'd608;
	wire by1 = v >= 10'd101 && v <= 10'd139, by2 = v >= 10'd150 && v <= 10'd188;
	wire box = (v == 10'd101 && bx1 && !(h >= 10'd36 && h < 10'd84)) || (v == 10'd139 && bx1) || (by1 && (h == 10'd31 || h == 10'd608))
	        || (v == 10'd150 && ((bx2 && !(h >= 10'd36 && h < 10'd108)) || (bx3 && !(h >= 10'd220 && h < 10'd340)))) || (v == 10'd188 && (bx2 || bx3))
	        || (by2 && (h == 10'd31 || h == 10'd204 || h == 10'd212 || h == 10'd608));

	// level meter right of the LCD: peaks, falling once per frame, 72 pixels
	logic [15:0] pl, pr;
	wire  [15:0] al = l[15] ? ~l : l, ar = r_in[15] ? ~r_in : r_in;
	always_ff @(posedge clk) begin
		if (frame_end) begin pl <= pl - (pl >> 4) - (pl != 0); pr <= pr - (pr >> 4) - (pr != 0); end
		if (strobe) begin if (al > pl) pl <= al; if (ar > pr) pr <= ar; end
	end
	initial begin pl = 16'd0; pr = 16'd0; end
	localparam MX = 10'd536;
	wire in_ml = v >= 10'd30 && v < 10'd36, in_mr = v >= 10'd38 && v < 10'd44;
	wire in_m  = (in_ml || in_mr) && h >= MX && h < MX + 10'd72;
	logic [10:0] lvl; always_ff @(posedge clk) lvl <= {4'd0, in_ml ? pl[14:8] : pr[14:8]} * 11'd9;
	wire m_on  = h < MX + {3'd0, lvl[10:4]};

	always_ff @(posedge clk) if (ce_pix) begin
		hs <= hs_c; vs <= vs_c; de <= de_c;
		{r, g, b} <= !rom_loaded ? (rom_bad ? 24'h600000 : 24'h303000) : 24'h101018;
		if (lcd_bg) {r, g, b} <= dot ? 24'h102010 : 24'h80c040;
		if (box) {r, g, b} <= 24'h304060;
		if (lab_on) {r, g, b} <= lab_rgb;
		if (in_m) {r, g, b} <= !m_on ? 24'h202028 : h >= MX + 10'd63 ? 24'hff4000 : 24'h20c040;
		if (scope_on) {r, g, b} <= scope_rgb;
		if (tab_on) {r, g, b} <= tab_rgb;
		if (in_msg && dot) {r, g, b} <= 24'hd0d8f0;
		if (!de_c) {r, g, b} <= 24'd0;
	end
endmodule
