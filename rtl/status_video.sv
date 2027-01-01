// Status screen, 640x480 at about 60 Hz (progressive or interlaced, see vid_timing.sv): program number, MIDI activity, output level, waveform, spectrum
module status_video (
	input  logic        clk,                      // 72 MHz
	input  logic        il,                       // interlaced 15 kHz
	output logic        ce_pix,
	output logic        hs, vs, de, f1,
	output logic [7:0]  r, g, b,
	input  logic [10:0] program_no,
	input  logic [79:0] program_name,         // 10 characters
	input  logic        edited,               // bank letter in lower case
	input  logic [15:0] model,                // 2 characters: made for another Virus model
	input  logic [4:0]  midi_channel,         // 0 = omni, 1-16
	input  logic        ed_on,                // a part of the multi is edited: text of the lower line, the number is in model
	input  logic [127:0] ed_txt,
	input  logic        msg_on,
	input  logic [127:0] msg,                 // 16 characters, lower line
	input  logic        running, rom_bad, rom_loaded, rom_need2, midi,
	input  logic        cc_valid,
	input  logic [6:0]  cc_num, cc_val,
	input  logic        strobe,
	input  logic [15:0] l, r_in,
	input  logic        multi,                // filter curve: one voice to its end instead of always the newest
	input  logic        t_sx, t_sy, t_rd,     // stores and loads of the DSP
	input  logic [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra
);
	logic [9:0] h, v; logic hs_c, vs_c, de_c, frame_end;
	vid_timing timing (.clk, .il, .ce_pix, .h, .v, .hs(hs_c), .vs(vs_c), .de(de_c), .f1, .frame_end);
	// peak meters (decay once per video frame), MIDI lamp
	logic [15:0] pl, pr; logic [4:0] lamp;
	wire [15:0] al = l[15] ? ~l : l, ar = r_in[15] ? ~r_in : r_in;
	always_ff @(posedge clk) begin
		if (frame_end) begin pl <= pl - (pl >> 4) - (pl != 0); pr <= pr - (pr >> 4) - (pr != 0); if (lamp != 0) lamp <= lamp - 5'd1; end
		if (strobe) begin if (al > pl) pl <= al; if (ar > pr) pr <= ar; end
		if (midi) lamp <= 5'd8;
	end
	// digits, 3x5 font
	logic [3:0] d2, d1, d0; logic [6:0] n;
	always_comb begin
		n = program_no[6:0];
		d2 = (n >= 7'd100) ? 4'd1 : 4'd0; n = n - ((n >= 7'd100) ? 7'd100 : 7'd0);
		d1 = 4'd0; for (int i = 1; i < 10; i++) if (n >= 7'(i * 10)) d1 = 4'(i);
		d0 = 4'(n - d1 * 10);
	end
	// LCD of the Virus A: HD44780, 2 x 16 characters of 5 x 8 dots, dot pitch 4 pixels. Texts and positions as in the front panel software.
	// The same grid goes on at the right of the LCD: columns 18 and 19 show the Virus model a sound was made for.
	(* ramstyle = "M10K" *) logic [4:0] font [1024];
	`include "lcd_font.svh"
	localparam LX = 10'd52, LY = 10'd23;                                      // first dot
	logic [4:0] cc_; logic [2:0] cd; logic [1:0] cs;                          // column, dot, pixel
	logic [3:0] rd; logic row; logic [1:0] rs;                                // dot line, row, pixel line
	logic       vin;
	logic       pvis, pup; logic [7:0] pch, lch; logic [4:0] fq;
	param_display param_display (.clk, .cc_valid, .cc(cc_num), .val(cc_val), .frame(frame_end), .visible(pvis), .upper(pup), .col(row ? {1'b0, cc_[3:0]} : {1'b1, 4'(cc_[3:0] - 4'd2)}), .ch(pch));
	always_ff @(posedge clk) if (ce_pix) begin
		if (h == LX - 10'd1) begin cc_ <= 5'd0; cd <= 3'd0; cs <= 2'd0; end
		else begin
			cs <= cs + 2'd1;
			if (cs == 2'd3) begin if (cd == 3'd5) begin cd <= 3'd0; if (cc_ != 5'd31) cc_ <= cc_ + 5'd1; end else cd <= cd + 3'd1; end
		end
		if (h == 10'd0) begin                                                    // from v: lines come in steps of 2 in interlace mode
			logic [9:0] dy; logic [7:0] q;
			dy = v - LY; q = dy[9:2];
			vin <= v >= LY && q < 8'd18; row <= q >= 8'd9; rd <= 4'(q >= 8'd9 ? q - 8'd9 : q); rs <= dy[1:0];
		end
	end
	wire [7:0] bank = 8'h41 + {4'd0, program_no[10:7]} + ((program_no[10:7] == 4'd10) ? 8'd10 : 8'd0) + (edited ? 8'h20 : 8'h00);   // A-J, U
	wire [127:0] start_txt = rom_bad ? " wrong firmware!" : !rom_loaded ? (rom_need2 ? "+ 2nd file, OSD " : "  no firmware!  ") : "   starting...  ";
	logic [31:0] num;
	always_comb begin
		num = {bank, (d2 != 0) ? {8'h31, 4'h3, d1, 4'h3, d0} : (d1 != 0) ? {4'h3, d1, 4'h3, d0, 8'h20} : {4'h3, d0, 16'h2020}};
		lch = 8'h20;
		if (cc_[4]) begin if (!row && running && cc_[3:1] == 3'd1) lch = cc_[0] ? model[7:0] : model[15:8]; end
		else if (!running) begin if (!row) lch = 8'(start_txt >> {4'd15 - cc_[3:0], 3'd0}); end
		else if (!row) begin
			if (cc_[3:0] == 4'd0) lch = (midi_channel == 5'd0) ? 8'h20 : {4'd0, 4'(midi_channel - 5'd1)};
			else if (pvis && pup && !msg_on && cc_[3:0] >= 4'd2) lch = pch;
			else if (cc_[3:0] >= 4'd6) lch = 8'(program_name >> {4'd15 - cc_[3:0], 3'd0});
			else if (cc_[3:0] >= 4'd2) lch = 8'(num >> {2'(4'd5 - cc_[3:0]), 3'd0});
		end else lch = msg_on ? 8'(msg >> {4'd15 - cc_[3:0], 3'd0}) : pvis ? pch : ed_on ? 8'(ed_txt >> {4'd15 - cc_[3:0], 3'd0}) : 8'h20;
		if (lch[7] || (lch < 8'h20 && lch > 8'h10)) lch = 8'h20;
	end
	always_ff @(posedge clk) fq <= font[{lch[6:0], rd[2:0]}];
	wire in_lcd = (h >= 10'd32) && (h < 10'd452) && (v >= 10'd10) && (v < 10'd104);
	wire bezel  = (h >= 10'd26) && (h < 10'd458) && (v >= 10'd4) && (v < 10'd110);
	wire in_d   = vin && (v >= LY) && (rd != 4'd8) && (cd != 3'd5) && (cs != 2'd3) && (rs != 2'd3) && (h >= LX);
	wire dot    = in_d && (cc_ < 5'd16);                                      // a dot of the display, on or off
	wire on     = in_d && fq[3'd4 - cd];
	wire tag    = on && (cc_ >= 5'd18) && (cc_ < 5'd20);
	// level meters, 128 pixels, MIDI lamp
	wire bar_l = (v >= 10'd68) && (v < 10'd76) && (h >= 10'd480) && (h < 10'd480 + {3'd0, pl[14:8]});
	wire bar_r = (v >= 10'd84) && (v < 10'd92) && (h >= 10'd480) && (h < 10'd480 + {3'd0, pr[14:8]});
	wire bar_bg = ((v >= 10'd68 && v < 10'd76) || (v >= 10'd84 && v < 10'd92)) && (h >= 10'd480) && (h < 10'd608);
	wire lampa = (v >= 10'd28) && (v < 10'd44) && (h >= 10'd592) && (h < 10'd608);

	// waveform and spectrum, lines 118..448
	logic scope_on; logic [23:0] scope_rgb;
	scope_view scope (.clk, .ce_pix, .h, .v, .frame_end, .strobe, .l(l), .r(r_in), .on(scope_on), .rgb(scope_rgb));
	logic fil_on, fil_shown; logic [23:0] fil_rgb;
	filter_view filters (.clk, .ce_pix, .multi, .t_sx, .t_sy, .t_rd, .t_xa, .t_xd, .t_ya, .t_yd, .t_xq, .t_ra, .h, .v, .frame_end, .shown(fil_shown), .on(fil_on), .rgb(fil_rgb));
	wire dim = fil_shown && v >= 10'd288 && v < 10'd448 && h >= 10'd32 && h < 10'd608;

	// labels and keys
	logic lab_on; logic [23:0] lab_rgb;
	label_view labels (.clk, .h, .v, .shift(1'b0), .off(1'b0), .hide(1'b0), .leds(32'd0), .on(lab_on), .rgb(lab_rgb));

	always_ff @(posedge clk) if (ce_pix) begin
		de <= de_c; hs <= hs_c; vs <= vs_c;
		{r, g, b} <= rom_bad ? 24'h600000 : !rom_loaded ? 24'h303000 : 24'h080818;
		if (scope_on) {r, g, b} <= dim ? {1'b0, scope_rgb[23:17], 1'b0, scope_rgb[15:9], 1'b0, scope_rgb[7:1]} + 24'h04040c : scope_rgb;
		if (fil_on) {r, g, b} <= fil_rgb;
		if (bezel) {r, g, b} <= 24'h101010;
		if (in_lcd) {r, g, b} <= (dot && on) ? 24'h18280c : dot ? 24'h93c027 : 24'h9ac82c;
		if (tag) {r, g, b} <= 24'h8090c0;
		if (bar_bg) {r, g, b} <= 24'h141c34;
		if (bar_l || bar_r) {r, g, b} <= (h > 10'd592) ? 24'hff4000 : 24'h20c040;
		if (lampa) {r, g, b} <= (lamp != 0) ? 24'h40a0ff : 24'h102040;
		if (lab_on) {r, g, b} <= lab_rgb;
	end
endmodule
