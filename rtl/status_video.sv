// Status screen, 640x480 at about 60 Hz: program number, MIDI activity, output level, waveform, spectrum
module status_video (
	input  logic        clk,                      // 72 MHz, pixel rate 24 MHz
	output logic        ce_pix,
	output logic        hs, vs, de,
	output logic [7:0]  r, g, b,
	input  logic [10:0] program_no,
	input  logic [79:0] program_name,         // 10 characters
	input  logic        edited,               // bank letter in lower case
	input  logic [15:0] model,                // 2 characters: made for another Virus model
	input  logic [4:0]  midi_channel,         // 0 = omni, 1-16
	input  logic        msg_on,
	input  logic [127:0] msg,                 // 16 characters, lower line
	input  logic        running, rom_bad, rom_loaded, midi,
	input  logic        cc_valid,
	input  logic [6:0]  cc_num, cc_val,
	input  logic        strobe,
	input  logic [15:0] l, r_in
);
	logic [1:0] div; logic [9:0] h, v;
	localparam HT = 10'd764, VT = 10'd524;
	wire frame_end = ce_pix && h == HT - 1 && v == VT - 1;
	always_ff @(posedge clk) begin
		div <= (div == 2'd2) ? 2'd0 : div + 2'd1; ce_pix <= (div == 2'd0);
		if (ce_pix) begin
			h <= (h == HT - 1) ? 10'd0 : h + 10'd1;
			if (h == HT - 1) v <= (v == VT - 1) ? 10'd0 : v + 10'd1;
		end
	end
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
		if (h == 10'd0) begin
			if (v == LY) begin vin <= 1'b1; row <= 1'b0; rd <= 4'd0; rs <= 2'd0; end
			else begin rs <= rs + 2'd1; if (rs == 2'd3) begin if (rd == 4'd8) begin rd <= 4'd0; row <= 1'b1; if (row) vin <= 1'b0; end else rd <= rd + 4'd1; end end
		end
	end
	wire [7:0] bank = 8'h41 + {4'd0, program_no[10:7]} + ((program_no[10:7] == 4'd10) ? 8'd10 : 8'd0) + (edited ? 8'h20 : 8'h00);   // A-J, U
	wire [127:0] start_txt = rom_bad ? " wrong firmware!" : !rom_loaded ? "  no firmware!  " : "   starting...  ";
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
		end else lch = msg_on ? 8'(msg >> {4'd15 - cc_[3:0], 3'd0}) : pvis ? pch : 8'h20;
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
	wire bar_l = (v >= 10'd70) && (v < 10'd78) && (h >= 10'd480) && (h < 10'd480 + {3'd0, pl[14:8]});
	wire bar_r = (v >= 10'd82) && (v < 10'd90) && (h >= 10'd480) && (h < 10'd480 + {3'd0, pr[14:8]});
	wire bar_bg = ((v >= 10'd70 && v < 10'd78) || (v >= 10'd82 && v < 10'd90)) && (h >= 10'd480) && (h < 10'd608);
	wire lampa = (v >= 10'd28) && (v < 10'd44) && (h >= 10'd592) && (h < 10'd608);

	// waveform, lines 119..278, columns 32..607
	logic signed [7:0] yl, yr, yl1, yr1;
	logic signed [10:0] cy;
	waveform waveform (.clk, .strobe, .l(l), .r(r_in), .vblank(frame_end), .x(h - 10'd32), .yl, .yr);
	always_ff @(posedge clk) if (ce_pix) begin yl1 <= yl; yr1 <= yr; end
	wire in_x = (h >= 10'd32) && (h < 10'd608);
	wire in_w = in_x && (v >= 10'd119) && (v < 10'd279);
	assign cy = 11'sd198 - $signed({1'b0, v});
	function automatic logic trace(input logic signed [7:0] ya, input logic signed [7:0] yb, input logic signed [10:0] c, input logic first);
		// vertical line from the previous to this point
		trace = (c == 11'(ya)) || (!first && ((c > 11'(ya) && c < 11'(yb)) || (c < 11'(ya) && c > 11'(yb))));
	endfunction
	wire tr_l = in_w && trace(yl, yl1, cy, h == 10'd32);
	wire tr_r = in_w && trace(yr, yr1, cy, h == 10'd32);

	// spectrum, lines 288..447 (0.75 dB per line), 96 columns of 6 pixels
	logic [6:0] sc; logic [2:0] sp; logic [7:0] bar, peak;
	always_ff @(posedge clk) if (ce_pix) begin
		if (h == 10'd31) begin sc <= 7'd0; sp <= 3'd0; end
		else if (sp == 3'd5) begin sp <= 3'd0; if (sc != 7'd95) sc <= sc + 7'd1; end
		else sp <= sp + 3'd1;
	end
	spectrum spectrum (.clk, .strobe, .l(l), .r(r_in), .start(frame_end), .col(sc), .bar, .peak);
	wire in_s = in_x && (v >= 10'd288) && (v < 10'd448);
	wire [9:0] up = 10'd448 - v;                              // 1 = lowest line
	wire sbar = in_s && (sp != 3'd5) && (up <= {2'd0, bar});
	wire spk  = in_s && (sp != 3'd5) && (up == {2'd0, peak}) && (peak != 8'd0);
	// frames and grid: 24 dB lines, zero line
	wire frame = (in_x && (v == 10'd118 || v == 10'd279 || v == 10'd287 || v == 10'd448))
	          || (((v >= 10'd118 && v <= 10'd279) || (v >= 10'd287 && v <= 10'd448)) && (h == 10'd31 || h == 10'd608));
	wire grid = (in_w && v == 10'd198) || (in_s && up[4:0] == 5'd0);

	always_ff @(posedge clk) if (ce_pix) begin
		de <= (h < 10'd640) && (v < 10'd480);
		hs <= (h >= 10'd656) && (h < 10'd720);
		vs <= (v >= 10'd490) && (v < 10'd492);
		{r, g, b} <= rom_bad ? 24'h600000 : !rom_loaded ? 24'h303000 : 24'h080818;
		if (grid) {r, g, b} <= 24'h1c2440;
		if (frame) {r, g, b} <= 24'h304060;
		if (sbar) {r, g, b} <= (up > 10'd128) ? 24'hff5020 : (up > 10'd96) ? 24'he0c020 : (up > 10'd48) ? 24'h30c050 : 24'h2080a0;
		if (spk) {r, g, b} <= 24'he0e0ff;
		if (tr_r) {r, g, b} <= 24'hff8030;
		if (tr_l) {r, g, b} <= tr_r ? 24'hffffff : 24'h30e0ff;
		if (bezel) {r, g, b} <= 24'h101010;
		if (in_lcd) {r, g, b} <= (dot && on) ? 24'h18280c : dot ? 24'h93c027 : 24'h9ac82c;
		if (tag) {r, g, b} <= 24'h8090c0;
		if (bar_bg) {r, g, b} <= 24'h141c34;
		if (bar_l || bar_r) {r, g, b} <= (h > 10'd592) ? 24'hff4000 : 24'h20c040;
		if (lampa) {r, g, b} <= (lamp != 0) ? 24'h40a0ff : 24'h102040;
	end
endmodule
