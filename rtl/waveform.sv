// Oscilloscope memory: 576 points per channel, every second sample (25 ms), triggered on the rising zero crossing of L+R
module waveform (
	input  logic        clk,
	input  logic        strobe,
	input  logic signed [15:0] l, r,
	input  logic        vblank,             // buffers are exchanged here
	input  logic [9:0]  x,                  // display column, data one clock later
	output logic signed [7:0] yl, yr        // -80 .. 79
);
	(* ramstyle = "M10K" *) logic [15:0] mem [2048];
	logic show, full, armed, run, half; logic [9:0] wp; logic [10:0] tmo;
	function automatic logic signed [7:0] sc(input logic signed [15:0] s);
		logic signed [18:0] t; t = s * 19'sd5; sc = 8'(t >>> 11);
	endfunction
	wire signed [16:0] m = l + r;
	logic [15:0] q;
	always_ff @(posedge clk) begin
		q <= mem[{show, x}];
		if (strobe) half <= !half;
		if (strobe && half) begin
			if (!run && !full) begin
				tmo <= tmo + 11'd1;
				if (m < -17'sd400) armed <= 1'b1;
				if ((armed && m >= 0) || tmo == 11'd1500) begin run <= 1'b1; wp <= 10'd0; end
			end
			if (run) begin
				mem[{!show, wp}] <= {sc(l), sc(r)}; wp <= wp + 10'd1;
				if (wp == 10'd575) begin run <= 1'b0; full <= 1'b1; end
			end
		end
		if (vblank && full) begin show <= !show; full <= 1'b0; armed <= 1'b0; tmo <= 11'd0; end
	end
	assign {yl, yr} = q;
	initial begin show = 0; full = 0; armed = 0; run = 0; half = 0; tmo = 0; wp = 0; for (int i = 0; i < 2048; i++) mem[i] = 16'd0; end
endmodule
