// LCD text for the controller received last, laid out like on the Virus A. Rebuilt for every message.
//   panel knob: lower line "Cutoff      87<"      others: name in the upper line (14 characters, right aligned), value in the lower one
module param_display (
	input  logic        clk,
	input  logic        cc_valid,
	input  logic [6:0]  cc, val,
	input  logic        frame,              // once per video frame
	output logic        visible,            // for about 2.5 s after the last change
	output logic        upper,              // name is in the upper line
	input  logic [4:0]  col,                // 0-15 lower line, 16-29 name for the upper line
	output logic [7:0]  ch
);
	(* ramstyle = "M10K" *) logic [7:0] txt [3072];
	`include "param_tab.svh"
	logic [11:0] ta; logic [7:0] tq;
	always_ff @(posedge clk) tq <= txt[ta];

	(* ramstyle = "MLAB, no_rw_check" *) logic [7:0] line [32];
	assign ch = line[col];
	logic [6:0] c, v; logic [7:0] age; logic [5:0] n; logic [2:0] ph; logic busy, pend; logic [7:0] nq;

	localparam S_WAVE = 6'd0, S_SAW = 6'd1, S_PULSE = 6'd2, S_LEFT = 6'd3, S_CENTER = 6'd4, S_RIGHT = 6'd5, S_INF = 6'd6, S_SINE = 6'd7, S_TRI = 6'd8, S_OFF = 6'd9, S_TWIN = 6'd10;
	logic [3:0] typ, cnt; logic [5:0] first;
	logic       use_s, neg, sgn; logic [5:0] sidx; logic [7:0] num;          // value text: name or number
	assign {typ, first, cnt} = ptype(c);
	always_comb begin
		use_s = 1'b0; sidx = 6'd0; neg = 1'b0; sgn = 1'b0; num = {1'b0, v};
		if (typ == 4'd1 || typ == 4'd2 || typ == 4'd3 || typ == 4'd4) begin
			sgn = 1'b1; neg = !v[6]; num = v[6] ? {2'b00, v[5:0]} : 8'd64 - {1'b0, v};
		end
		case (typ)
			4'd2: begin use_s = (v == 7'd0) || (v == 7'd64) || (v == 7'd127); sidx = (v == 7'd0) ? S_WAVE : v[0] ? S_PULSE : S_SAW; end
			4'd3: begin use_s = (v == 7'd0) || (v == 7'd64) || (v == 7'd127); sidx = (v == 7'd0) ? S_LEFT : v[0] ? S_RIGHT : S_CENTER; end
			4'd4: begin use_s = (v == 7'd64); sidx = S_INF; end
			4'd5: begin use_s = (v < {3'd0, cnt}); sidx = first + v[5:0]; end
			4'd6: begin use_s = (v < 7'd2); sidx = v[0] ? S_TRI : S_SINE; num = {1'b0, v} + 8'd1; end                                     // wave number
			4'd7: begin use_s = (v < 7'd2); sidx = v[0] ? S_TWIN : S_OFF; num = (v > 7'd11) ? 8'd12 : {1'b0, v} + 8'd1; end                // voices
			4'd8: begin use_s = (v == 7'd0); sidx = S_OFF; end
			default: ;
		endcase
	end
	logic h; logic [3:0] t, u; logic [6:0] r;
	always_comb begin
		h = (num >= 8'd100); r = 7'(num - (h ? 8'd100 : 8'd0));
		t = 4'd0; for (int i = 1; i < 10; i++) if (r >= 7'(i * 10)) t = 4'(i);
		u = 4'(r - t * 7'd10);
	end
	wire  [3:0] p = 4'(n - 6'd5);                                             // value: columns 5 to 14
	wire        in_v = (n >= 6'd5) && (n <= 6'd14);
	wire  [7:0] sg = !sgn ? " " : neg ? "-" : "+";
	logic [7:0] nch;                                                          // number, right aligned
	always_comb case (p)
		4'd9: nch = {4'h3, u};
		4'd8: nch = (h || t != 4'd0) ? {4'h3, t} : sg;
		4'd7: nch = h ? "1" : (t != 4'd0) ? sg : " ";
		default: nch = " ";
	endcase
	wire  [7:0] vch = !in_v ? " " : use_s ? tq : nch;

	always_ff @(posedge clk) begin
		if (frame && age != 8'd0) age <= age - 8'd1;
		ph <= ph + 3'd1;
		if (busy) case (ph)
			3'd0: ta <= {1'b0, c, n[3:0]};                                    // name
			3'd2: nq <= tq;
			3'd3: ta <= {2'b10, sidx, p};                                     // value name
			3'd5: line[n[4:0]] <= n[4] ? nq : (n == 6'd15) ? 8'h10 : (vch != " ") ? vch : (n < 6'd8 && !upper) ? nq : " ";
			3'd7: begin n <= n + 6'd1; if (n == 6'd31) busy <= 1'b0; end
			default: ;
		endcase
		else if (pend) case (ph)
			3'd0: ta <= {1'b0, c, 4'd15};                                     // layout flag of this controller
			3'd2: upper <= (tq != "P");
			3'd7: begin pend <= 1'b0; busy <= 1'b1; n <= 6'd0; end
			default: ;
		endcase
		if (cc_valid) begin c <= cc; v <= val; age <= 8'd150; ph <= 3'd0; busy <= 1'b0; pend <= 1'b1; end
	end
	assign visible = (age != 8'd0);
	initial begin age = 8'd0; busy = 1'b0; pend = 1'b0; c = 7'd0; v = 7'd0; upper = 1'b0; end
endmodule
