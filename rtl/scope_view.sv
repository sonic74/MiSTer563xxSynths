// Oscilloscope and spectrum of both cores: a layer for the 640x480 screen, x 31..608, lines 118..448 (HALF: 149..448, combinational from h and v, as the
// screens draw everything one pixel later). Left cyan, right orange; spectrum of L+R, 30 Hz..20 kHz, 0.75 dB per line, 24 dB grid.
module scope_view #(parameter bit FS40K = 1'b0, parameter bit HALF = 1'b0) (     // sample rate: 46875 Hz or 40 kHz; HALF: smaller, x 31..320, 144 instead of 160 lines each
	input  logic        clk, ce_pix,
	input  logic [9:0]  h, v,
	input  logic        frame_end,
	input  logic        strobe,
	input  logic signed [15:0] l, r,
	output logic        on,
	output logic [23:0] rgb
);
	localparam logic [9:0] XE = HALF ? 10'd320 : 10'd608;      // right edge
	localparam logic [2:0] BW = HALF ? 3'd2 : 3'd5;            // width of a bar without the gap
	localparam logic [9:0] WT = HALF ? 10'd149 : 10'd118, WB = HALF ? 10'd294 : 10'd279, WC = HALF ? 10'd222 : 10'd198, ST = HALF ? 10'd303 : 10'd287;   // frames, zero line
	// waveform, between the frames WT and WB, columns 32..607 (319)
	logic signed [7:0] yl, yr, yl1, yr1;
	logic signed [10:0] cy;
	waveform #(.POINTS(HALF ? 288 : 576)) waveform (.clk, .strobe, .l(l), .r(r), .vblank(frame_end), .x(h - 10'd32), .yl, .yr);
	always_ff @(posedge clk) if (ce_pix) begin yl1 <= zl; yr1 <= zr; end
	function automatic logic signed [7:0] fit(input logic signed [7:0] y); logic signed [11:0] t; t = y * 12'sd7; fit = HALF ? 8'(t >>> 3) : y; endfunction
	wire signed [7:0] zl = fit(yl), zr = fit(yr);
	wire in_x = (h >= 10'd32) && (h < XE);
	wire in_w = in_x && (v > WT) && (v < WB);
	assign cy = $signed({1'b0, WC}) - $signed({1'b0, v});
	function automatic logic trace(input logic signed [7:0] ya, input logic signed [7:0] yb, input logic signed [10:0] c, input logic first);
		// vertical line from the previous to this point
		trace = (c == 11'(ya)) || (!first && ((c > 11'(ya) && c < 11'(yb)) || (c < 11'(ya) && c > 11'(yb))));
	endfunction
	wire tr_l = in_w && trace(zl, yl1, cy, h == 10'd32);
	wire tr_r = in_w && trace(zr, yr1, cy, h == 10'd32);

	// spectrum, from the frame ST to line 447 (0.75 dB per line, HALF: 0.86 dB), 96 columns of 6 (3) pixels
	logic [6:0] sc; logic [2:0] sp; logic [7:0] bar, peak;
	always_ff @(posedge clk) if (ce_pix) begin
		if (h == 10'd31) begin sc <= 7'd0; sp <= 3'd0; end
		else if (sp == BW) begin sp <= 3'd0; if (sc != 7'd95) sc <= sc + 7'd1; end
		else sp <= sp + 3'd1;
	end
	spectrum #(.FS40K(FS40K)) spectrum (.clk, .strobe, .l(l), .r(r), .start(frame_end), .col(sc), .bar, .peak);
	wire in_s = in_x && (v > ST) && (v < 10'd448);
	wire [7:0] barh = HALF ? bar - {3'd0, bar[7:3]} : bar, peakh = HALF ? peak - {3'd0, peak[7:3]} : peak;
	wire [9:0] up = 10'd448 - v;                              // 1 = lowest line
	wire sbar = in_s && (sp != BW) && (up <= {2'd0, barh});
	wire spk  = in_s && (sp != BW) && (up == {2'd0, peakh}) && (peakh != 8'd0);
	// frames and grid: 24 dB lines, zero line
	wire frame = (in_x && (v == WT || v == WB || v == ST || v == 10'd448))
	          || (((v >= WT && v <= WB) || (v >= ST && v <= 10'd448)) && (h == 10'd31 || h == XE));
	wire grid = (in_w && v == WC) || (in_s && (HALF ? (up == 10'd28 || up == 10'd56 || up == 10'd84 || up == 10'd112 || up == 10'd140) : up[4:0] == 5'd0));

	always_comb begin
		on = 1'b0; rgb = 24'd0;
		if (grid) begin on = 1'b1; rgb = 24'h1c2440; end
		if (frame) begin on = 1'b1; rgb = 24'h304060; end
		if (sbar) begin on = 1'b1; rgb = (up > (HALF ? 10'd112 : 10'd128)) ? 24'hff5020 : (up > (HALF ? 10'd84 : 10'd96)) ? 24'he0c020 : (up > (HALF ? 10'd42 : 10'd48)) ? 24'h30c050 : 24'h2080a0; end
		if (spk) begin on = 1'b1; rgb = 24'he0e0ff; end
		if (tr_r) begin on = 1'b1; rgb = 24'hff8030; end
		if (tr_l) begin on = 1'b1; rgb = tr_r ? 24'hffffff : 24'h30e0ff; end
	end
endmodule
