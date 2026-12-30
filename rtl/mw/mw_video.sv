// Screen of the Microwave core, 640x480 at about 60 Hz: the 2 x 40 character LCD of the front panel (5x8 dots, HD44780 font),
// the LEDs below it, a MIDI lamp. Background red: wrong firmware file, dark yellow: no firmware.
module mw_video (
	input  logic        clk,                      // 72 MHz, pixel rate 24 MHz
	output logic        ce_pix,
	output logic        hs, vs, de,
	output logic [7:0]  r, g, b,
	output logic [6:0]  lcd_ra,
	input  logic [7:0]  lcd_rd,
	input  logic [31:0] leds,
	input  logic        midi, rom_bad, rom_loaded
);
	logic [1:0] div; logic [9:0] h, v;
	localparam HT = 10'd764, VT = 10'd524;
	always_ff @(posedge clk) begin
		div <= (div == 2'd2) ? 2'd0 : div + 2'd1; ce_pix <= (div == 2'd0);
		if (ce_pix) begin
			h <= (h == HT - 1) ? 10'd0 : h + 10'd1;
			if (h == HT - 1) v <= (v == VT - 1) ? 10'd0 : v + 10'd1;
		end
	end
	logic [4:0] lamp;
	always_ff @(posedge clk) begin
		if (ce_pix && h == 0 && v == 0 && lamp != 0) lamp <= lamp - 5'd1;
		if (midi) lamp <= 5'd8;
	end
	(* ramstyle = "M10K" *) logic [4:0] font [1024];
	`include "lcd_font.svh"

	// LCD: x 80..559 (40 characters of 12 pixels: 5 dots of 2 pixels and a gap), y 200..253 (2 lines of 27: 8 dots of 3 pixels and a gap)
	localparam X0 = 10'd80, Y0 = 10'd200;
	wire in_lcd = h >= X0 && h < X0 + 10'd480 && v >= Y0 && v < Y0 + 10'd54;
	// column and pixel within the character counted along the line, dot row along the frame
	logic [5:0] col; logic [3:0] cx; logic line; logic [4:0] ry; logic [1:0] r3; logic [2:0] dotrow;
	always_ff @(posedge clk) if (ce_pix) begin
		if (h == X0 - 10'd1) begin col <= 6'd0; cx <= 4'd0; end
		else if (cx == 4'd11) begin cx <= 4'd0; col <= col + 6'd1; end
		else cx <= cx + 4'd1;
		if (h == HT - 1) begin
			if (v == Y0 - 10'd1) begin line <= 1'b0; ry <= 5'd0; r3 <= 2'd0; dotrow <= 3'd0; end
			else if (ry == 5'd26) begin line <= 1'b1; ry <= 5'd0; r3 <= 2'd0; dotrow <= 3'd0; end
			else begin ry <= ry + 5'd1; if (r3 == 2'd2) begin r3 <= 2'd0; dotrow <= dotrow + 3'd1; end else r3 <= r3 + 2'd1; end
		end
	end
	assign lcd_ra = {line ? 7'd40 : 7'd0} + {1'b0, col};
	// pipeline: character (this clock), font row (next), pixel
	logic [2:0] dr1; logic [3:0] cx1, cx2; logic in1, in2, vis1, vis2;
	logic [4:0] fq;
	always_ff @(posedge clk) if (ce_pix) begin
		dr1 <= dotrow; cx1 <= cx; in1 <= in_lcd; vis1 <= ry < 5'd24;
		fq <= font[{lcd_rd[6:0], dr1}]; cx2 <= cx1; in2 <= in1; vis2 <= vis1;
	end
	// note: fq is looked up with the character of the previous clock (two pixel delay, the grid is shifted by two pixels)
	wire dot = in2 && vis2 && cx2 < 4'd10 && fq[4 - cx2[3:1]];

	// LEDs: 32 small squares at y 280
	// LEDs: 32 squares of 10 pixels every 15 pixels from x 80
	logic [4:0] ledn; logic [3:0] lx15;
	always_ff @(posedge clk) if (ce_pix) begin
		if (h == X0 - 10'd1) begin ledn <= 5'd0; lx15 <= 4'd0; end
		else if (lx15 == 4'd14) begin lx15 <= 4'd0; ledn <= ledn + 5'd1; end
		else lx15 <= lx15 + 4'd1;
	end
	wire in_led = v >= 10'd280 && v < 10'd290 && h >= X0 && h < X0 + 10'd480 && lx15 < 4'd10;
	wire in_midi = v >= 10'd150 && v < 10'd166 && h >= 10'd540 && h < 10'd556;

	always_ff @(posedge clk) if (ce_pix) begin
		hs <= !(h >= 10'd656 && h < 10'd752);
		vs <= !(v >= 10'd490 && v < 10'd492);
		de <= h < 10'd640 && v < 10'd480;
		{r, g, b} <= !rom_loaded ? (rom_bad ? 24'h600000 : 24'h303000) : 24'h101018;
		if (in_lcd) {r, g, b} <= dot ? 24'h102010 : 24'h80c040;
		if (in_led) {r, g, b} <= leds[ledn] ? 24'hff3020 : 24'h301010;
		if (in_midi) {r, g, b} <= lamp != 0 ? 24'h20ff20 : 24'h103010;
		if (!(h < 10'd640 && v < 10'd480)) {r, g, b} <= 24'd0;
	end
endmodule
