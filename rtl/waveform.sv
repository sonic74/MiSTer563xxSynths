// Oscilloscope memory: 576 points (or POINTS) per channel, every second sample (25 ms). Records all the time, every picture shows the latest rising zero crossing
// of L+R behind which all these points are there; without one (silence, very low notes) the latest points
module waveform #(parameter int POINTS = 576) (
	input  logic        clk,
	input  logic        strobe,
	input  logic signed [15:0] l, r,
	input  logic        vblank,             // the part to show is selected here
	input  logic [9:0]  x,                  // display column, data one clock later
	output logic signed [7:0] yl, yr        // -80 .. 79
);
	localparam logic [10:0] N = 11'(POINTS);
	(* ramstyle = "M10K" *) logic [15:0] mem [2048];      // ring: 576 shown + up to 400 written during a picture + age of the crossing
	(* ramstyle = "M10K" *) logic        trg [1024];      // crossing at this point?
	logic half, armed, tq, found; logic [10:0] wp, at, start, age;
	function automatic logic signed [7:0] sc(input logic signed [15:0] s);
		logic signed [18:0] t; t = s * 19'sd5; sc = 8'(t >>> 11);
	endfunction
	wire signed [16:0] m = l + r;
	wire         we = strobe && half;
	wire         hit = armed && m >= 0;
	wire  [10:0] rd = start + {1'b0, x};
	wire  [10:0] old = wp - N;                            // from here on N points are complete
	logic [15:0] q;
	always_ff @(posedge clk) begin
		q <= mem[rd];
		if (we) mem[wp] <= {sc(l), sc(r)};
	end
	always_ff @(posedge clk) begin
		tq <= trg[old[9:0]];
		if (we) trg[wp[9:0]] <= hit;
	end
	always_ff @(posedge clk) begin
		if (strobe) half <= !half;
		if (we) begin
			wp <= wp + 11'd1;
			if (m < -17'sd400) armed <= 1'b1; else if (hit) armed <= 1'b0;
			if (tq) begin at <= old; found <= 1'b1; age <= N; end
			else if (age == 11'd1500) found <= 1'b0;
			else age <= age + 11'd1;
		end
		if (vblank) start <= found ? at : old;
	end
	assign {yl, yr} = q;
	initial begin half = 0; armed = 0; found = 0; wp = 0; at = 0; start = 0; age = 0; end
endmodule
