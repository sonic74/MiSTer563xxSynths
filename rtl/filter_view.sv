// Response of the two filters of a voice over the spectrum of the Virus (x 32..607, lines 288..447, 0.75 dB per line, 30 Hz - 20 kHz like the bars).
// Listens to the DSP program of the Virus A: it calculates complete second order filters for every voice, first filter 1, then filter 2, in X $620-$624
// (NOTES.md, tools/vatrace/filter_log.h). One voice is shown: the newest note, in multi mode one voice to its end or for 4 s, then the newest.
// The curve is calculated once per picture by a small floating point unit, program: tools/gen/gen_filter.py.
module filter_view (
	input  logic        clk, ce_pix,
	input  logic        multi,
	// stores and loads of the DSP, one clock late
	input  logic        t_sx, t_sy, t_rd,
	input  logic [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra,
	input  logic [9:0]  h, v,
	input  logic        frame_end,
	output logic        shown,                     // there is a curve: the spectrum behind it is dimmed
	output logic        on,
	output logic [23:0] rgb
);
	`include "filter_prog.svh"
	// ---- listening
	logic [23:0] c1 [5], c2 [5], y6 [6], g1, hc1 [5], hc2 [5], hm, hg1, hg2; logic [12:0] hf1, hf2;
	logic pass, act, twice, done; logic [1:0] rt; logic [3:0] vc, nv; logic vok, note;
	logic htw; logic [1:0] hrt;
	logic [23:0] va; logic vn, vs, pr1, pr2;                                         // address of a voice's state ($2f919 + $35 n) -> number
	function automatic logic [4:0] voice(input logic [23:0] a);
		voice = 5'd0; for (int i = 0; i < 16; i++) if (a == 24'h2f919 + 24'(i * 53)) voice = {1'b1, 4'(i)};
	endfunction
	// pointers to the filter routines: single sound X $58c, $58e, parts $25a64, $25a66 + $188 n
	function automatic logic part(input logic [23:0] a);
		part = a == 24'h58c; for (int i = 0; i < 16; i++) if (a == 24'h25a64 + 24'(i * 392)) part = 1'b1;
	endfunction
	logic [23:0] xq1;
	always_ff @(posedge clk) begin
		done <= 1'b0; note <= 1'b0; vn <= 1'b0; vs <= 1'b0;
		if (t_sx && t_xa == 24'h620) begin if (pass) c2[0] <= t_xd; else c1[0] <= t_xd; end
		if (t_sx && t_xa == 24'h621) begin if (pass) c2[1] <= t_xd; else c1[1] <= t_xd; end
		if (t_sx && t_xa == 24'h623) begin if (pass) c2[3] <= t_xd; else c1[3] <= t_xd; end
		if (t_sx && t_xa == 24'h624) begin if (pass) c2[4] <= t_xd; else c1[4] <= t_xd; end
		if (t_sx && t_xa == 24'h622) begin                                           // the last one
			if (pass) c2[2] <= t_xd; else c1[2] <= t_xd;
			pass <= 1'b1; if (pass) begin act <= 1'b0; done <= act && vok; end
		end
		for (int i = 0; i < 6; i++) if (t_sy && t_ya == 24'h2ddc6 + 24'(i)) y6[i] <= t_yd;
		if (t_sy && t_ya == 24'h2ddcc) begin pass <= 1'b0; act <= 1'b1; g1 <= y6[4]; va <= t_yd; vs <= 1'b1; end
		else if (t_sx && t_xa[23:12] == 12'h02f) begin va <= t_xa + 24'd14; vn <= 1'b1; end
		if (vs) {vok, vc} <= voice(va);
		if (vn) {note, nv} <= voice(va);
		pr1 <= act && t_rd && part(t_ra); pr2 <= act && t_rd && part(t_ra - 24'd2); xq1 <= t_xq;
		if (pr1) twice <= xq1 == 24'h27d3c;                                          // others: 27d09, 27d08 (parallel), 2b607 (split)
		if (pr2) rt <= xq1 == 24'h27da4 ? 2'd1 : xq1 == 24'h2b623 ? 2'd2 : 2'd0;     // serial: 27d68
	end
	// ---- notes: number of the note per voice, and whether the voice is still calculated
	(* ramstyle = "MLAB, no_rw_check" *) logic [19:0] nr [16];
	logic [19:0] cnt, nq, best, selnr; logic [2:0] life [16]; logic [3:0] bestv, sel; logic [7:0] age; logic any, live;
	always_ff @(posedge clk) if (note) nr[nv] <= cnt;

	// ---- picture: choose the voice, wait for its next calculation, then calculate the curve
	typedef enum logic [3:0] { IDLE, SCAN0, SCAN, SEL, WAITC, FET, DEC, RD, X1, X2, X3, X4, OUT1, OUT2 } st_t;
	st_t st = IDLE;
	logic [4:0] k; logic [18:0] tmo;
	logic [7:0] pc, lpc; logic [22:0] ir; logic [9:0] col;
	wire [2:0] i_c = ir[22:20], i_op = ir[19:17]; wire [4:0] i_d = ir[16:12]; wire [5:0] i_a = ir[11:6], i_b = ir[5:0];
	(* ramstyle = "MLAB, no_rw_check" *) logic [27:0] rfa [32], rfb [32];
	logic we; logic [4:0] wa; logic [27:0] wd, ra, rb, ka, kb;
	always_ff @(posedge clk) begin if (we) begin rfa[wa] <= wd; rfb[wa] <= wd; end ra <= rfa[i_a[4:0]]; rb <= rfb[i_b[4:0]]; ka <= konst(i_a[4:0]); kb <= konst(i_b[4:0]); end
	wire [27:0] a = i_a[5] ? ka : ra, b = i_b[5] ? kb : rb;
	logic run;
	always_comb case (i_c)
		3'd1: run = htw && hrt != 2'd3;
		3'd2: run = hrt == 2'd0 && !hm[23];
		3'd3: run = hrt == 2'd0 && hm[23];
		3'd4: run = hrt == 2'd1;
		3'd5: run = hrt == 2'd2;
		default: run = 1'b1;
	endcase
	// whole numbers for LD
	function automatic logic signed [27:0] sx(input logic [23:0] z); sx = {{4{z[23]}}, z}; endfunction
	localparam logic signed [27:0] ONE = 28'sd8388608;
	logic signed [27:0] li, l0, l1, l2; logic [23:0] z0, z1, z2, z3, z4;
	always_comb begin
		z0 = i_a[3:0] < 4'd6 ? hc1[0] : hc2[0]; z1 = i_a[3:0] < 4'd6 ? hc1[1] : hc2[1]; z2 = i_a[3:0] < 4'd6 ? hc1[2] : hc2[2];
		z3 = i_a[3:0] < 4'd6 ? hc1[3] : hc2[3]; z4 = i_a[3:0] < 4'd6 ? hc1[4] : hc2[4];
		case (i_a[3:0])
			4'd0, 4'd6:  begin l0 = 28'sd0; l1 = sx(z0) + sx(z2); l2 = sx(z1); end
			4'd1, 4'd7:  begin l0 = 28'sd0; l1 = sx(z0) + sx(z2); l2 = 28'sd0; end
			4'd2, 4'd8:  begin l0 = 28'sd0; l1 = sx(z0) - sx(z2); l2 = 28'sd0; end
			4'd3, 4'd9:  begin l0 = ONE; l1 = -sx(z4); l2 = -sx(z3); end
			4'd4, 4'd10: begin l0 = ONE; l1 = -sx(z4); l2 = 28'sd0; end
			4'd5, 4'd11: begin l0 = ONE; l1 = sx(z4); l2 = 28'sd0; end
			4'd12: begin l0 = sx(hm); l1 = 28'sd0; l2 = 28'sd0; end
			4'd13: begin l0 = sx(hg1); l1 = 28'sd0; l2 = 28'sd0; end
			4'd14: begin l0 = sx(hg2); l1 = 28'sd0; l2 = 28'sd0; end
			default: begin l0 = hm[23] ? ONE + sx(hm) : ONE - sx(hm); l1 = 28'sd0; l2 = 28'sd0; end
		endcase
	end
	// arithmetic
	logic [35:0] pr; logic sg, sb; logic signed [9:0] ex; logic [27:0] big_, sml, mg; logic [4:0] lz; logic signed [9:0] df; logic subt;
	wire [26:0] ma = {a[17:0], 9'd0}, mb = {b[17:0], 9'd0};
	wire signed [9:0] ea = 10'(signed'(a[26:18])), eb = 10'(signed'(b[26:18]));
	wire bsign = b[27] ^ (i_op == 3'd2);
	wire agtb = b[17:0] == 18'd0 || (a[17:0] != 18'd0 && ea >= eb);
	wire [27:0] shl = mg << lz;
	// logarithms (base 2, 6 fraction bits) of |N1|^2, |D1|^2, |N2|^2, |D2|^2, |K|^2, g1^2, g2^2, M^2
	logic signed [15:0] lg [8]; logic signed [17:0] f1, f2, tot, e1, e2; logic [9:0] o1, o2;
	// 4 lines per factor 2 in power (3.01 dB), 0 dB: 116 lines up (open filters have 0.7). Within 0.75 lines the height of the column before is kept (flat lines do not flicker)
	function automatic logic [7:0] lines(input logic signed [17:0] l, input logic [7:0] o, input logic first);
		logic signed [17:0] y, d; d = l + 18'sd1856 - 18'(signed'({6'd0, o, 4'd0}));
		y = (l + 18'sd1864) >>> 4; lines = (!first && d < 18'sd12 && d > -18'sd12) ? o : y < 0 ? 8'd0 : y > 160 ? 8'd160 : 8'(y);
	endfunction
	function automatic logic [17:0] mag(input logic signed [17:0] l); mag = l < 0 ? 18'(-l) : 18'(l); endfunction
	logic fw; logic [9:0] fa; logic [9:0] q1, q2;
	(* ramstyle = "M10K, no_rw_check" *) logic [9:0] mem1 [1024];
	(* ramstyle = "M10K, no_rw_check" *) logic [9:0] mem2 [1024];
	always_ff @(posedge clk) begin if (fw) begin mem1[fa] <= o1; mem2[fa] <= o2; end q1 <= mem1[10'(h - 10'd32)]; q2 <= mem2[10'(h - 10'd32)]; end
	logic signed [11:0] x1, x2; logic spl;
	wire [25:0] sc1 = hf1 * 13'd327, sc2 = hf2 * 13'd327;                          // column = cutoff * 0.0798 - 36

	always_ff @(posedge clk) begin
		we <= 1'b0; fw <= 1'b0;
		if (note) cnt <= cnt + 20'd1;
		for (int i = 0; i < 16; i++) if (done && vc == 4'(i)) life[i] <= 3'd4; else if (frame_end && life[i] != 3'd0) life[i] <= life[i] - 3'd1;
		nq <= nr[k[3:0]];
		case (st)
			IDLE: if (frame_end) begin k <= 5'd0; any <= 1'b0; best <= 20'd0; st <= SCAN0; if (age != 8'd255) age <= age + 8'd1; end
			SCAN0: st <= SCAN;
			SCAN: begin
				if (life[k[3:0]] != 3'd0 && nq >= best) begin best <= nq; bestv <= k[3:0]; any <= 1'b1; end
				if (k[3:0] == sel) live <= life[k[3:0]] != 3'd0 && nq == selnr;
				k <= k + 5'd1; st <= k == 5'd15 ? SEL : SCAN0;
			end
			SEL: begin
				tmo <= 19'd300000; st <= IDLE;
				if (any) begin
					if (!(multi && live && age < 8'd240)) begin sel <= bestv; selnr <= best; live <= 1'b1; if (sel != bestv || selnr != best || !multi) age <= 8'd0; end
					st <= WAITC;
				end
			end
			WAITC: begin                                                              // at most 4 ms; a voice is calculated at least every 1.4 ms
				tmo <= tmo - 19'd1; if (tmo == 19'd0) st <= IDLE;
				if (done && vc == sel) begin
					for (int i = 0; i < 5; i++) begin hc1[i] <= c1[i]; hc2[i] <= c2[i]; end
					hm <= y6[5]; hg1 <= g1; hg2 <= y6[4]; htw <= twice; hrt <= rt; hf1 <= y6[0][12:0]; hf2 <= y6[1][12:0];
					pc <= 8'd0; col <= 10'd0; st <= FET;
				end
			end
			FET: begin ir <= prog(pc); pc <= pc + 8'd1; st <= DEC; end
			DEC: begin
				x1 <= 12'(sc1[25:12]) - 12'sd36; x2 <= 12'(sc2[25:12]) - 12'sd36; spl <= hrt == 2'd2;
				st <= RD;
				if (!run) st <= FET;
				else if (i_op == 3'd5) begin lpc <= pc; st <= FET; end
				else if (i_op == 3'd6) st <= OUT1;
			end
			RD: begin                                                                  // operands arrived
				pr <= a[17:0] * b[17:0];
				df <= agtb ? ea - eb : eb - ea; sg <= agtb ? a[27] : bsign; sb <= agtb ? bsign : a[27];
				big_ <= {1'b0, agtb ? ma : mb}; sml <= {1'b0, agtb ? mb : ma}; ex <= (agtb ? ea : eb) - 10'sd26;
				li <= l0 + ((l1 + l2) <<< 1);
				st <= X1;
			end
			X1: begin
				if (i_op == 3'd0) begin mg <= {1'b0, pr[35:9]}; ex <= ea + eb - 10'sd25; sg <= a[27] ^ b[27]; end
				else if (i_op == 3'd3) begin mg <= li < 0 ? 28'(-li) : 28'(li); sg <= li < 0; ex <= -10'sd23; end
				else sml <= df > 10'sd27 ? 28'd0 : sml >> df[4:0];
				subt <= sg != sb;
				st <= (i_op == 3'd1 || i_op == 3'd2) ? X2 : X3;
				if (i_op == 3'd4) begin lg[i_d[2:0]] <= a[17:0] == 18'd0 ? -16'sd6400 : 16'({ea, 6'd0}) + 16'(logt(a[16:11])); st <= FET; end
			end
			X2: begin
				if (!subt) mg <= big_ + sml; else if (big_ >= sml) mg <= big_ - sml; else begin mg <= sml - big_; sg <= sb; end
				st <= X3;
			end
			X3: begin lz <= 5'd0; for (int i = 0; i < 28; i++) if (mg[i]) lz <= 5'(27 - i); st <= X4; end
			X4: begin
				we <= 1'b1; wa <= i_d;
				wd <= mg == 28'd0 ? 28'd0 : {sg, 9'(ex + 10'sd27 - 10'(lz)), shl[27:10]};
				st <= FET;
			end
			OUT1: begin
				f1 <= 18'(lg[0]) - 18'(lg[1]); f2 <= 18'(lg[2]) - 18'(lg[3]);
				st <= OUT2;
			end
			OUT2: begin
				// color: the filter that changes more (without its gain, 0.4 = 1.2 dB), in parallel the one that is 1.2 dB louder
				o1[9:8] <= spl ? 2'd1 : hrt == 2'd1 ? (e1 > 18'sd26 ? 2'd1 : e1 < -18'sd26 ? 2'd2 : 2'd0) : (mag(e1) > 18'd26 && mag(e1) >= mag(e2)) ? 2'd1 : mag(e2) > 18'd26 ? 2'd2 : 2'd0;
				o1[7:0] <= lines(spl ? f1 - 18'sd64 : tot, o1[7:0], col == 10'd0); o2 <= {2'd2, spl ? lines(f2, o2[7:0], col == 10'd0) : 8'd0};
				fw <= 1'b1; fa <= col; col <= col + 10'd1; pc <= lpc; st <= col == 10'd575 ? IDLE : FET;
				if (col == 10'd575) shown <= 1'b1;
			end
			default: st <= IDLE;
		endcase
	end
	always_comb tot = 18'(lg[4]) - 18'(lg[1]) - 18'(lg[3]) + (hrt == 2'd1 ? 18'sd0 : hm[23] ? 18'(lg[2]) : 18'(lg[0]));
	// a filter that is hardly heard because of the balance (m beyond +-0.5) has no color
	always_comb begin e1 = hrt == 2'd1 ? f1 + 18'(lg[7]) - f2 : (hm[23] && !hm[22]) ? 18'sd0 : f1 - 18'(lg[5]); e2 = (!hm[23] && hm[22]) ? 18'sd0 : f2 - 18'(lg[6]); end
	initial begin st = IDLE; shown = 1'b0; cnt = 20'd1; for (int i = 0; i < 16; i++) begin nr[i] = 20'd0; life[i] = 3'd0; end sel = 4'd0; selnr = 20'd0; age = 8'd0; live = 1'b0; act = 1'b0; pass = 1'b0; vok = 1'b0; twice = 1'b0; rt = 2'd0; we = 1'b0; fw = 1'b0; end

	// ---- drawing
	logic [7:0] p1, p2;                                                            // the column before
	always_ff @(posedge clk) if (ce_pix) begin p1 <= q1[7:0]; p2 <= q2[7:0]; end
	wire in = shown && h >= 10'd32 && h < 10'd608 && v >= 10'd288 && v < 10'd448;
	wire [9:0] up = 10'd448 - v, cx = h - 10'd32;
	function automatic logic trace(input logic [7:0] y, input logic [7:0] yb, input logic [9:0] u, input logic first);   // two lines high, joined with the column before
		logic [7:0] lo, hi;
		lo = (first || y <= yb) ? y : 8'(yb + 8'd1); hi = (first || y >= yb) ? y : 8'(yb - 8'd1);
		trace = (y != 8'd0 || (yb != 8'd0 && !first)) && u >= {2'd0, lo} && u <= {2'd0, hi} + 10'd1;
	endfunction
	wire t1 = in && trace(q1[7:0], p1, up, cx == 10'd0), t2 = in && trace(q2[7:0], p2, up, cx == 10'd0);
	function automatic logic mark(input logic signed [11:0] x, input logic [9:0] c, input logic [9:0] u);               // dotted line with a triangle at the bottom
		logic signed [11:0] d; d = 12'(signed'({2'b00, c})) - x; if (d < 0) d = -d;
		mark = (d == 0 && v[2:1] == 2'd0) || (u <= 10'd6 && d + 12'(signed'({2'b00, u})) <= 12'sd6);
	endfunction
	wire m1 = in && mark(x1, cx, up), m2 = in && mark(x2, cx, up);
	logic [1:0] cs; logic [23:0] cc;
	always_comb begin
		on = t1 || t2 || m1 || m2;
		cs = t1 ? q1[9:8] : t2 ? 2'd2 : m1 ? 2'd1 : 2'd2;
		cc = cs == 2'd1 ? 24'h40f0ff : cs == 2'd2 ? 24'hff9038 : 24'hf0f4ff;
		rgb = live ? cc : {1'b0, cc[23:17], 1'b0, cc[15:9], 1'b0, cc[7:1]};            // the note has ended: the last curve, darker
	end
endmodule
