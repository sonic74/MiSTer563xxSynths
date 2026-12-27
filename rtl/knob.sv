// Controller value -> new parameter value without jumps.
//  mode 1: absolute knob. Its movement is taken relative to the way left on the knob, so both ends are always reached.
//          The first message of a knob only tells where it is.
//  mode 2: relative, 1.. = up, 127.. = down.  mode 3: relative, 65.. = up, 63.. = down
// Values have 8 fractional bits. Parameters with few settings use the whole knob (mode 1) or 8 ticks per setting (2, 3).
module knob (
	input  logic       clk, rst,
	input  logic [1:0] mode,
	input  logic       start,
	input  logic [6:0] num, val,             // stay valid until done
	input  logic [6:0] cur, max,             // sampled 3 clocks after start
	output logic       done,
	output logic [6:0] result
);
	(* ramstyle = "M10K, no_rw_check" *) logic [21:0] mem [128];       // last knob value, parameter value with fraction
	logic [127:0] known;
	logic [21:0] mq; logic [1:0] mode_q;
	logic [4:0]  st;
	logic        ok, up;
	logic [14:0] c, top; logic [6:0] last, d, room;
	logic [15:0] way;
	logic [22:0] p; logic [7:0] rem; logic [22:0] q;
	logic [6:0]  mx;
	wire         sw = (max == 7'd1);         // switches: many factory sounds store "on" as 127
	wire  [6:0]  cu = (sw && cur != 7'd0) ? 7'd1 : cur;
	assign mx = (cu > max) ? cu : max;       // never cut off an unusual value of a loaded sound
	wire  [7:0]  sub = {rem[6:0], p[22]};
	wire  [7:0]  rel = (mode == 2'd2) ? {val[6], val} : {1'b0, val} - 8'd64;
	logic [15:0] amount; logic [15:0] nx;
	always_comb begin
		amount = (mode == 2'd1) ? q[15:0] : (mx < 7'd16) ? {4'd0, d, 5'd0} : {1'b0, d, 8'd0};
		nx = up ? {1'b0, c} + amount : {1'b0, c} - amount;
		if (up && (nx[15] || nx[14:0] > top)) nx = {1'b0, top};
		if (!up && nx[15]) nx = 16'd0;
	end
	always_ff @(posedge clk) begin
		mq <= mem[num]; done <= 1'b0; mode_q <= mode;
		if (st != 5'd0) st <= st + 5'd1;
		case (st)
			5'd0: if (start) st <= 5'd1;
			5'd3: begin
				top <= {mx, 8'hff}; last <= mq[21:15];
				c <= (known[num] && mq[14:8] == cu) ? mq[14:0] : {cu, 8'h80};
				ok <= known[num] || (mode != 2'd1);
				if (mode == 2'd1) begin up <= (val > mq[21:15]); d <= (val > mq[21:15]) ? val - mq[21:15] : mq[21:15] - val; end
				else begin up <= !rel[7]; d <= rel[7] ? 7'(-rel) : rel[6:0]; end
			end
			5'd4: begin room <= up ? 7'd127 - last : last; way <= up ? {1'b0, top} - {1'b0, c} : {1'b0, c}; end
			5'd5: begin p <= 23'(way * d); rem <= 8'd0; q <= 23'd0; end
			5'd29: begin
				if (ok) c <= nx[14:0];
			end
			5'd30: begin mem[num] <= {val, c}; known[num] <= 1'b1; result <= (c[14:8] == cu) ? cur : c[14:8]; done <= 1'b1; st <= 5'd0; end
			default: if (st >= 5'd6 && st <= 5'd28) begin                       // way * d / room, 23 steps
				p <= {p[21:0], 1'b0};
				if (sub >= {1'b0, room} && room != 7'd0) begin rem <= sub - {1'b0, room}; q <= {q[21:0], 1'b1}; end
				else begin rem <= sub; q <= {q[21:0], 1'b0}; end
			end
		endcase
		if (rst) st <= 5'd0;
		if (rst || mode != mode_q) known <= 128'd0;
	end
	initial begin st = 5'd0; known = 128'd0; end
endmodule
