// Video timing of both cores, from a 72 MHz clock.
//  il = 0: 640x480 progressive, 24 MHz pixels, 764 x 524 -> 31.4 kHz, 60 Hz.
//  il = 1: 640x480 interlaced for 15 kHz screens, 12 MHz pixels, 764 x 262.5 -> 15.7 kHz, 59.8 fields per second.
//          The top field (even lines, 263 lines with the sync half a line later) and the bottom field (odd lines, 262 lines) alternate.
// h and v are the position in the 640x480 picture (in interlace mode v = 2 * line + field), so the drawing code is the same in both modes.
// hs, vs, de belong to h and v (register them together with the picture); f1 = 1 in the top field (MiSTer's scaler: field of the even lines).
module vid_timing (
	input  logic       clk,
	input  logic       il,
	output logic       ce_pix,
	output logic [9:0] h, v,
	output logic       hs, vs, de, f1,
	output logic       frame_end              // last pixel of a frame (of a field in interlace mode)
);
	localparam HT = 10'd764;
	logic [2:0] div;
	logic [9:0] ln;                           // line of the frame / field
	logic       odd, il_q;
	wire  [9:0] last = !il_q ? 10'd523 : odd ? 10'd261 : 10'd262;
	always_ff @(posedge clk) begin
		div <= (div >= (il_q ? 3'd5 : 3'd2)) ? 3'd0 : div + 3'd1;
		ce_pix <= (div == 3'd0);
		if (ce_pix) begin
			h <= (h == HT - 1) ? 10'd0 : h + 10'd1;
			if (h == HT - 1) begin
				if (ln >= last) begin
					ln <= 10'd0; odd <= il ? !odd : 1'b0; il_q <= il;   // the mode changes only at a frame end
				end else ln <= ln + 10'd1;
			end
		end
	end
	initial begin div = 3'd0; ln = 10'd0; h = 10'd0; odd = 1'b0; il_q = 1'b0; end
	assign v = il_q ? {ln[8:0], odd} : ln;
	assign f1 = il_q && !odd;
	assign frame_end = ce_pix && h == HT - 1 && ln >= last;
	wire [19:0] pos = {ln, h};                // line and pixel, compared together for the half line
	always_comb begin
		if (!il_q) begin
			hs = h >= 10'd656 && h < 10'd752;
			vs = ln >= 10'd490 && ln < 10'd492;
			de = h < 10'd640 && ln < 10'd480;
		end else begin
			hs = h >= 10'd658 && h < 10'd714;     // 4.7 us
			vs = odd ? (pos >= {10'd244, 10'd658} && pos < {10'd247, 10'd658})
			         : (pos >= {10'd245, 10'd276} && pos < {10'd248, 10'd276});   // half a line (382 pixels) later
			de = h < 10'd640 && ln < 10'd240;
		end
	end
endmodule
