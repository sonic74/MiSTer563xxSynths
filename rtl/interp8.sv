// 8x oversampling of the 46875 Hz audio (375 kHz, one value every 192 clocks at 72 MHz) with a 320 tap low pass.
// MiSTer resamples the core output to 48 kHz; without this the mirror images of the held samples would alias.
// Between the 375 kHz points the output follows a straight line in 16 steps (6 MHz): the filter in MiSTer's audio_out
// samples its input with some jitter, larger steps would turn into noise there. Not faster: audio_out (24.576 MHz) only
// takes over a value that it reads twice in a row.
module interp8 #(
	parameter int PHASE = 192,                     // clocks per output point (input period / 8): 192 for 46875 Hz, 225 for 40 kHz at 72 MHz
	parameter int DIV = 12                         // clocks per ramp step, 16 * DIV <= PHASE
)(
	input  logic        clk, rst,
	input  logic        strobe,                    // new input sample, every 8 * PHASE clocks
	input  logic signed [23:0] in_l, in_r,
	output logic signed [15:0] out_l, out_r
);
	(* ramstyle = "M10K" *) logic signed [19:0] coef [512];
	`include "interp8_tab.svh"
	(* ramstyle = "M10K" *) logic [47:0] hist [64];
	initial for (int i = 0; i < 64; i++) hist[i] = 48'd0;

	logic [5:0]  wp;                               // newest sample is at wp - 1
	logic [2:0]  phase;
	logic [7:0]  t;                                // clock within the phase, 0..191
	logic [5:0]  ra; logic [8:0] ca;
	logic [47:0] hq; logic signed [19:0] cq;
	logic signed [23:0] xl, xr; logic signed [19:0] cc;
	logic signed [43:0] pl, pr;
	logic signed [49:0] al, ar;

	function automatic logic signed [25:0] pt(input logic signed [49:0] a);    // 2.18 coefficient removed, two bits headroom (peaks up to 4 x full scale)
		pt = 26'((a + 50'sd131072) >>> 18);
	endfunction
	function automatic logic signed [15:0] rs(input logic signed [31:0] a);    // ramp value: 26.4 -> 16 bit, round, saturate
		logic signed [31:0] v;
		v = (a + 32'sd2048) >>> 12;
		rs = (v > 32'sd32767) ? 16'sh7fff : (v < -32'sd32768) ? 16'sh8000 : 16'(v);
	endfunction
	logic signed [25:0] tl, tr;                    // point the ramp runs to
	logic signed [26:0] dl, dr;
	logic signed [31:0] ql, qr;
	logic [3:0]  div;

	always_ff @(posedge clk) begin
		if (strobe) begin hist[wp] <= {in_l, in_r}; wp <= wp + 6'd1; phase <= 3'd0; t <= 8'd0; end
		else if (t == 8'(PHASE - 1)) begin t <= 8'd0; phase <= phase + 3'd1; end
		else t <= t + 8'd1;

		// tap k (0..39): address at t = k+1, data t = k+2, operands k+3, product k+4, sum k+5
		ra <= wp - 6'd1 - t[5:0]; ca <= {phase, t[5:0]};
		hq <= hist[ra]; cq <= coef[ca];
		{xl, xr} <= hq; cc <= cq;
		pl <= xl * cc; pr <= xr * cc;
		if (t == 8'd4) begin al <= 50'd0; ar <= 50'd0; end
		else if (t >= 8'd5 && t < 8'd45) begin al <= al + pl; ar <= ar + pr; end
		// ramp: 16 steps of a 16th of the distance, ends exactly on the point
		div <= (div == 4'(DIV - 1)) ? 4'd0 : div + 4'd1;
		if (t == 8'd60) begin
			tl <= pt(al); tr <= pt(ar); dl <= pt(al) - tl; dr <= pt(ar) - tr;
			ql <= {{2{tl[25]}}, tl, 4'd0}; qr <= {{2{tr[25]}}, tr, 4'd0}; div <= 4'd0;
		end else if (div == 4'(DIV - 1)) begin ql <= ql + dl; qr <= qr + dr; end
		out_l <= rs(ql); out_r <= rs(qr);
		if (rst) begin wp <= 6'd0; phase <= 3'd0; t <= 8'd0; tl <= 26'd0; tr <= 26'd0; dl <= 27'd0; dr <= 27'd0; ql <= 32'd0; qr <= 32'd0; end
	end
endmodule
