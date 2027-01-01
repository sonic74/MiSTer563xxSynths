// The wavetables being played, as a mesh of 61 waves (front: wave 0) with hidden lines removed, the waves of the sounding voices on top: wave 1 cyan,
// wave 2 orange. Right half of the scope area: x 329..607, lines 198..447. One table, or two smaller pictures if the voices use several ones.
// Listens to the DSP (registered in mw_dsp_mem): writes into the wave memory (8 banks of 64 waves of 128 samples; the shorter copies behind them are not
// needed), the wave read for voice k/2, oscillator k%2 before its result goes to Y $0c + k, the level of voice n in X $134 + 4 n ($800000 = silent).
// Drawn into the hidden one of two picture buffers, they change places at the end of a video frame.
module mw_table_view (
	input  logic        clk,
	input  logic        wv_we, input logic [16:0] wv_a, input logic [7:0] wv_d,
	input  logic        rs_we, input logic [4:0]  rs_k, input logic [8:0] rs_w,       // {bank, wave}
	input  logic        lv_we, input logic [3:0]  lv_n, input logic [1:0] lv_c,      // 0 = silent, 1-3 = brightness
	input  logic        multi,                                                        // two tables
	input  logic [9:0]  h, v,
	input  logic        frame_end,
	output logic        on,
	output logic [23:0] rgb
);
	localparam int W = 280, H = 250, N = W * H;
	localparam logic [9:0] X0 = 10'd329, Y0 = 10'd198;

	// copy of the waves, 7 bits are enough here
	logic [15:0] ra; logic [6:0] rq;
	ram_sdp #(.AW(16), .DW(7)) waves (.clk, .we(wv_we && !wv_a[7]), .wa({wv_a[16:8], wv_a[6:0]}), .wd(wv_d[7:1]), .re(1'b1), .ra(ra), .q(rq));
	// what the voices play
	(* ramstyle = "MLAB, no_rw_check" *) logic [8:0] pw [32]; logic [1:0] lv [10];
	logic load; logic [2:0] loadb;                                       // a table was written completely
	logic loadt;
	always_ff @(posedge clk) begin
		if (rs_we) pw[rs_k] <= rs_w;
		if (lv_we && lv_n < 4'd10) lv[lv_n] <= lv_c;
		if (loadt) load <= 1'b0;
		if (wv_we && wv_a[13:0] == {6'd60, 8'h7f}) begin load <= 1'b1; loadb <= wv_a[16:14]; end
	end

	// picture buffers: 0 nothing, 4 mesh, 1-3 wave 1, 5-7 wave 2 (dark to bright)
	(* ramstyle = "M10K, no_rw_check" *) logic [2:0] fb [2 * N];
	logic show, two, two_d;                                              // buffer on the screen; two pictures: being drawn, on the screen
	logic fw; logic [17:0] fa; logic [2:0] fd, fq, fq1; logic [17:0] da, lb;
	always_ff @(posedge clk) begin if (fw) fb[fa] <= fd; fq <= fb[da]; end

	// screen: the pixel behind h is read while h is there
	wire  [9:0] vy = v - Y0;
	wire  in_v = v >= Y0 && v < Y0 + 10'd250;
	logic [9:0] sy; logic [3:0] sh; wire [3:0] sb = two_d ? sy[6:3] : sy[7:4];
	always_ff @(posedge clk) begin
		lb <= {vy[8:0], 8'd0} + {vy[8:0], 4'd0} + {vy[8:0], 3'd0} + (show ? 18'(N) : 18'd0);
		da <= (in_v && h >= X0 - 10'd1 && h < X0 + 10'd278) ? lb + {8'd0, h - (X0 - 10'd1)} : 18'd0;
		fq1 <= fq;
		sy <= (two_d && vy >= 10'd130) ? vy - 10'd130 : vy; sh <= sb - {2'd0, sb[3:2]};     // brighter to the front
	end
	logic [2:0] px; logic [9:0] hl;
	always_ff @(posedge clk) begin hl <= h; if (h != hl) px <= fq1; end          // h moved on: fq1 belongs to the new one
	wire in_p = in_v && h >= X0 && h < X0 + 10'd279;
	wire edge_x = h == 10'd328 || h == 10'd608, edge_y = h >= 10'd328 && h <= 10'd608 && (v == 10'd197 || v == 10'd448 || (two_d && (v == 10'd318 || v == 10'd327)));
	always_comb begin
		on = 1'b0; rgb = 24'd0;
		if (edge_y || (edge_x && v >= 10'd197 && v <= 10'd448 && !(two_d && v > 10'd318 && v < 10'd327))) begin on = 1'b1; rgb = 24'h304060; end
		if (in_p && px != 3'd0) begin
			on = 1'b1;
			case (px)
				3'd1: rgb = 24'h1c7c98; 3'd2: rgb = 24'h28b0d0; 3'd3: rgb = 24'h40f0ff;
				3'd5: rgb = 24'h985020; 3'd6: rgb = 24'hd06c28; 3'd7: rgb = 24'hff9038;
				default: rgb = {8'h18 + {4'd0, sh}, 8'h3c + {2'd0, sh, 2'd0} + {3'd0, sh, 1'd0}, 8'h78 + {1'b0, sh, 3'd0}};
			endcase
		end
	end

	// which banks. Single mode: the one of the newest note or the one just loaded. Multi mode: two, by class: 3 waves are moving, 2 notes started in the last
	// 2 s, 1 sounding, 0 silent. A bank gives way to one with moving waves if its own do not move and it was shown for 2 s, to any other after 2 s of silence
	typedef enum logic [4:0] { S_WAIT, S_CNT0, S_CNT, S_UPD0, S_UPD, S_UPD1, S_BEST, S_SEL, S_SEL1, S_CLR, S_PIC, S_HCLR, S_ROW, S_RD0, S_RD1, S_RD2, S_AMP, S_Y, S_COL, S_HOR, S_HOR1, S_SEG, S_SEGW, S_NEXT, S_WAVE, S_WAVE1 } st_t;
	st_t st;
	logic [4:0] k; logic [2:0] a, b, best, newest; logic [1:0] bestc, ca_, cb_; logic [6:0] stay_a, stay_b, quiet_a, quiet_b; logic isnew, vic;
	logic [1:0] lvp [10]; logic [7:0] snd, moved, began; logic [1:0] cls [8];
	logic [6:0] mvc [8], nst [8]; logic [6:0] mv1, ns1;       // movement, falls by 1 per frame; frames since a note started, downwards
	(* ramstyle = "MLAB, no_rw_check" *) logic [8:0] pold [32]; logic [8:0] ko, kw; logic pow; logic [4:0] poa; logic [8:0] pod;
	always_ff @(posedge clk) if (pow) pold[poa] <= pod;
	wire [1:0] lk = lv[k[4:1]], lo = lvp[k[4:1]];
	// drawing
	logic       pic, over, second; logic [5:0] w; logic [6:0] s; logic [17:0] ca;
	logic [7:0] col; logic [9:0] x; logic signed [7:0] sm; logic signed [6:0] am; logic signed [10:0] yn, yo, yt, yp, yy; logic mid, first;
	(* ramstyle = "MLAB, no_rw_check" *) logic [9:0] hor [512]; logic [9:0] hq, hv; logic hw; logic [8:0] ha; logic [9:0] hd;
	always_ff @(posedge clk) begin if (hw) hor[ha] <= hd; hq <= hor[x[8:0]]; end
	wire [2:0] bank = pic ? b : a;
	wire signed [10:0] dy = two ? 11'({5'd0, w}) : 11'({4'd0, w, 1'b0} + {5'd0, w});
	wire signed [10:0] y0 = !two ? 11'sd214 : pic ? 11'sd220 : 11'sd90;
	wire signed [11:0] big7 = 12'(sm) * 12'sd7;
	// a point: address in two steps
	logic p0, p1; logic [8:0] py; logic [9:0] pxx, px1; logic [2:0] pcl, pcl1; logic [17:0] pl;
	wire vis = over || yy < $signed({1'b0, hv});
	always_ff @(posedge clk) begin
		fw <= 1'b0; hw <= 1'b0; p0 <= 1'b0; loadt <= 1'b0;
		p1 <= p0; px1 <= pxx; pcl1 <= pcl; pl <= {py, 8'd0} + {py, 4'd0} + {py, 3'd0} + (show ? 18'd0 : 18'(N));
		if (p1) begin fw <= 1'b1; fa <= pl + {8'd0, px1}; fd <= pcl1; end
		kw <= pw[k]; ko <= pold[k]; pow <= 1'b0;
		case (st)
			S_WAIT: if (frame_end) begin show <= !show; two_d <= two; k <= 5'd0; snd <= 8'd0; moved <= 8'd0; began <= 8'd0; isnew <= 1'b0; st <= S_CNT0; end
			S_CNT0: st <= S_CNT;
			S_CNT: begin
				if (lk != 2'd0) begin
					snd[kw[8:6]] <= 1'b1;
					if (lk > lo) begin began[kw[8:6]] <= 1'b1; newest <= kw[8:6]; isnew <= 1'b1; end
					else if (kw != ko && kw[8:6] == ko[8:6]) moved[kw[8:6]] <= 1'b1;
				end
				pow <= 1'b1; poa <= k; pod <= kw; if (k[0]) lvp[k[4:1]] <= lk;
				k <= k + 5'd1; st <= S_CNT0;
				if (k == 5'd19) begin k <= 5'd0; st <= S_UPD0; end
			end
			// one bank after the other: 4 up for a frame with movement, 1 down for every frame (single jumps do not count)
			S_UPD0: begin mv1 <= mvc[k[2:0]]; ns1 <= nst[k[2:0]]; st <= S_UPD; end
			S_UPD: begin
				if (moved[k[2:0]]) mv1 <= mv1 >= 7'd120 ? 7'd123 : mv1 + 7'd3; else if (mv1 != 7'd0) mv1 <= mv1 - 7'd1;
				if (began[k[2:0]]) ns1 <= 7'd120; else if (ns1 != 7'd0) ns1 <= ns1 - 7'd1;
				st <= S_UPD1;
			end
			S_UPD1: begin
				mvc[k[2:0]] <= mv1; nst[k[2:0]] <= ns1; cls[k[2:0]] <= mv1 >= 7'd16 ? 2'd3 : ns1 != 7'd0 ? 2'd2 : {1'b0, snd[k[2:0]]};
				k <= k + 5'd1; st <= S_UPD0; if (k == 5'd7) begin k <= 5'd0; bestc <= 2'd0; st <= S_BEST; end
			end
			S_BEST: begin
				if (k[2:0] != a && k[2:0] != b && cls[k[2:0]] > bestc) begin bestc <= cls[k[2:0]]; best <= k[2:0]; end
				ca_ <= cls[a]; cb_ <= cls[b];
				k <= k + 5'd1; if (k == 5'd7) st <= S_SEL;
			end
			S_SEL: begin
				if (stay_a != 7'd0) stay_a <= stay_a - 7'd1;
				if (stay_b != 7'd0) stay_b <= stay_b - 7'd1;
				quiet_a <= ca_ != 2'd0 ? 7'd120 : quiet_a != 7'd0 ? quiet_a - 7'd1 : 7'd0;
				quiet_b <= cb_ != 2'd0 ? 7'd120 : quiet_b != 7'd0 ? quiet_b - 7'd1 : 7'd0;
				vic <= cb_ <= ca_;                                               // the one to replace: b if equal
				st <= S_SEL1;
			end
			S_SEL1: begin
				if (load) loadt <= 1'b1;
				if (!multi) begin
					if (load) a <= loadb; else if (isnew) a <= newest;
				end else if (a == b) b <= a + 3'd1;
				else if (load && loadb != a && loadb != b && (vic ? cb_ : ca_) == 2'd0) begin if (vic) b <= loadb; else a <= loadb; end
				else if ((bestc == 2'd3 && (vic ? cb_ : ca_) != 2'd3 && (vic ? stay_b : stay_a) == 7'd0) || (bestc != 2'd0 && (vic ? quiet_b : quiet_a) == 7'd0)) begin
					if (vic) begin b <= best; stay_b <= 7'd120; quiet_b <= 7'd120; end else begin a <= best; stay_a <= 7'd120; quiet_a <= 7'd120; end
				end
				two <= multi;
				ca <= show ? 18'd0 : 18'(N); k <= 5'd0; pic <= 1'b0; st <= S_CLR;
			end
			S_CLR: begin                                                             // empty picture
				fw <= 1'b1; fa <= ca; fd <= 3'd0; ca <= ca + 18'd1;
				if (ca == (show ? 18'(N - 1) : 18'(2 * N - 1))) st <= S_PIC;
			end
			S_PIC: begin ha <= 9'd511; over <= 1'b0; second <= 1'b0; w <= 6'd0; st <= S_HCLR; end
			S_HCLR: begin hw <= 1'b1; hd <= 10'd1000; ha <= ha + 9'd1; if (ha == 9'd510) st <= S_ROW; end
			// one wave
			S_ROW: begin s <= 7'd0; col <= 8'd0; first <= 1'b1; st <= S_RD0; end
			S_RD0: begin ra <= {bank, w, s}; st <= S_RD1; end
			S_RD1: st <= S_RD2;
			S_RD2: begin sm <= {rq, 1'b0}; st <= S_AMP; end
			S_AMP: begin am <= two ? 7'(big7 >>> 5) : 7'(sm >>> 2); st <= S_Y; end
			S_Y: begin yn <= y0 - dy - 11'(am) + {10'd0, second}; mid <= s != 7'd0 && !s[0]; st <= S_COL; end
			S_COL: begin                                                             // x = 3/2 s: every second step has a column in between
				yt <= mid ? 11'((yn + yo) >>> 1) : yn; yp <= first ? yn : yo;
				x <= 10'd4 + {2'd0, col} + {4'd0, w} + {6'd0, w[5:2]};
				st <= S_HOR;
			end
			S_HOR: begin yy <= yt; st <= S_HOR1; end
			S_HOR1: begin hv <= hq; st <= S_SEG; end
			S_SEG: begin                                                             // from this point towards the one before
				if (vis && yy >= 11'sd0 && yy < 11'(H)) begin p0 <= 1'b1; py <= yy[8:0]; pxx <= x; pcl <= over ? {k[0], lk} : 3'd4; end
				if (yy == yt && !over && yt < $signed({1'b0, hv})) begin hw <= 1'b1; ha <= x[8:0]; hd <= yt[9:0]; end
				if (yt < yp) begin if (yy + 11'sd1 < yp) yy <= yy + 11'sd1; else st <= S_NEXT; end
				else if (yt > yp) begin if (yy - 11'sd1 > yp) yy <= yy - 11'sd1; else st <= S_SEGW; end
				else st <= S_NEXT;
			end
			S_SEGW: begin                                                            // upwards: the last point is the highest one
				if (!over && yy < $signed({1'b0, hv})) begin hw <= 1'b1; ha <= x[8:0]; hd <= yy[9:0]; end
				st <= S_NEXT;
			end
			S_NEXT: begin
				first <= 1'b0; col <= col + 8'd1;
				if (mid) begin mid <= 1'b0; yo <= yt; st <= S_COL; end
				else begin
					yo <= yn; s <= s + 7'd1; st <= S_RD0;
					if (s == 7'd127) begin
						if (!over) begin if (w == 6'd60) begin over <= 1'b1; k <= 5'd19; st <= S_WAVE; end else begin w <= w + (two ? 6'd2 : 6'd1); st <= S_ROW; end end
						else if (!second) begin second <= 1'b1; st <= S_ROW; end
						else if (k == 5'd0) begin if (two && !pic) begin pic <= 1'b1; st <= S_PIC; end else st <= S_WAIT; end
						else begin k <= k - 5'd1; st <= S_WAVE; end
					end
				end
			end
			// waves of the voices, two lines thick
			S_WAVE: begin second <= 1'b0; st <= S_WAVE1; end
			S_WAVE1: if (lk != 2'd0 && kw[8:6] == bank) begin w <= kw[5:0]; st <= S_ROW; end
			         else if (k == 5'd0) begin if (two && !pic) begin pic <= 1'b1; st <= S_PIC; end else st <= S_WAIT; end
			         else begin k <= k - 5'd1; st <= S_WAVE; end
			default: st <= S_WAIT;
		endcase
	end
	initial begin st = S_WAIT; show = 1'b0; two = 1'b0; two_d = 1'b0; for (int i = 0; i < 10; i++) begin lv[i] = 2'd0; lvp[i] = 2'd0; end
		for (int i = 0; i < 8; i++) begin mvc[i] = 7'd0; nst[i] = 7'd0; cls[i] = 2'd0; end a = 3'd0; b = 3'd1; stay_a = 7'd0; stay_b = 7'd0; quiet_a = 7'd0; quiet_b = 7'd0; isnew = 1'b0; pow = 1'b0; load = 1'b0; loadt = 1'b0; fw = 1'b0; hw = 1'b0; p0 = 1'b0; p1 = 1'b0; end
endmodule
