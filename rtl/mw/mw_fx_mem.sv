// Effects memory of the Microwave's DSP ($80000-$97fff, 96K words of 24 bits) in DDR3. The delay lines are read at addresses that move by
// one word per sample, at most 6 reads and 6 writes per sample: 16 lines of 8 words are kept here (fully associative, replaced in turn), the
// neighbour in the direction of travel is fetched ahead. A read that hits costs one extra clock. Writes go to DDR3 through a FIFO and into the
// line if it is here. Two words per 64 bits. One tag comparison per clock: stores first, then the fetch unit, then loads.
module mw_fx_mem (
	input  logic        clk, rst,
	// load of the DSP: l_req and l_addr stay until l_ok; l_q one clock after l_ok
	input  logic        l_req,
	input  logic [16:0] l_addr,
	output logic        l_ok,
	output logic [23:0] l_q,
	// store: taken in the clock with s_req and s_ok
	input  logic        s_req,
	input  logic [16:0] s_addr,
	input  logic [23:0] s_data,
	output logic        s_ok,
	// DDR3, read: bursts of 4 x 64 bits
	input  logic        d_busy,
	output logic        d_rd, d_we,
	output logic [16:1] d_addr,
	output logic [63:0] d_din,
	output logic [7:0]  d_be,
	input  logic [63:0] d_dout,
	input  logic        d_valid
);
	logic [13:0] tag [16];
	logic [15:0] val;
	// stores: 1 = comparison, 2 = write into the line
	logic        sv1, sv2; logic [16:0] sa1; logic [23:0] sd1, sd2; logic [2:0] so2;
	// FIFO of the writes
	(* ramstyle = "MLAB, no_rw_check" *) logic [40:0] wf [32];
	logic [4:0]  wf_w, wf_r; logic [5:0] wf_n; logic wf_full;
	wire         s_take = s_req && s_ok;
	assign s_ok = !wf_full;
	// fetch unit
	typedef enum logic [2:0] { F_IDLE, F_LOOK, F_TEST, F_WAIT, F_READ, F_DATA } fst_t;
	fst_t        fst;
	logic [13:0] fl; logic [3:0] fe, way; logic filling; logic [7:0] fmask; logic [1:0] beat;
	logic        bv; logic [1:0] bn; logic [63:0] bd; logic [3:0] be_; logic blast;
	// requests: a load that waits, lines to fetch ahead
	logic        dm; logic [13:0] dml;
	logic [13:0] pq [8]; logic [2:0] pq_w, pq_r; wire pq_any = pq_w != pq_r;

	// the comparison
	wire         look_f = fst == F_LOOK && !sv1;
	wire         look_l = l_req && !sv1 && !look_f;
	wire  [13:0] key = sv1 ? sa1[16:3] : look_f ? fl : l_addr[16:3];
	logic [15:0] m;
	always_comb for (int i = 0; i < 16; i++) m[i] = val[i] && tag[i] == key;
	logic        hit; logic [3:0] hi; logic lr;
	always_ff @(posedge clk) begin
		hit <= |m;
		hi[0] <= m[1] | m[3] | m[5] | m[7] | m[9] | m[11] | m[13] | m[15];
		hi[1] <= m[2] | m[3] | m[6] | m[7] | m[10] | m[11] | m[14] | m[15];
		hi[2] <= m[4] | m[5] | m[6] | m[7] | m[12] | m[13] | m[14] | m[15];
		hi[3] <= |m[15:8];
		lr <= look_l && !l_ok && !rst;             // the result belongs to the load that still waits
	end
	assign l_ok = lr && hit && !sv2 && !(filling && hi == fe);

	// lines: even and odd words. Port A: loads, stores; port B: fetched data
	wire         sw = sv2 && hit;
	wire  [5:0]  aa = {hi, sw ? so2[2:1] : l_addr[2:1]};
	wire         sm = sw && filling && hi == fe;                       // newer than what the fetch brings
	wire  [7:0]  skip = fmask | (sm ? 8'd1 << so2 : 8'd0);
	logic        odd; logic [23:0] q0, q1;
	ram_tdp #(.AW(6), .DW(24)) even_ram (.clk, .we_a(sw && !so2[0]), .re_a(1'b1), .a_a(aa), .d_a(sd2), .q_a(q0),
	                                     .we_b(bv && !skip[{bn, 1'b0}]), .re_b(1'b0), .a_b({be_, bn}), .d_b(bd[23:0]), .q_b());
	ram_tdp #(.AW(6), .DW(24)) odd_ram  (.clk, .we_a(sw && so2[0]), .re_a(1'b1), .a_a(aa), .d_a(sd2), .q_a(q1),
	                                     .we_b(bv && !skip[{bn, 1'b1}]), .re_b(1'b0), .a_b({be_, bn}), .d_b(bd[55:32]), .q_b());
	always_ff @(posedge clk) odd <= l_addr[0];
	assign l_q = odd ? q1 : q0;

	// direction of travel: second read of a line at another place
	logic [3:0]  lo [16]; logic [15:0] up, dn;                         // {valid, place of the last read}; already asked for the next / previous line
	logic        tv; logic [3:0] ti, tl; logic [2:0] to; logic [13:0] tg;
	wire         go_up = tv && tl[3] && to > tl[2:0] && !up[ti];
	wire         go_dn = tv && tl[3] && to < tl[2:0] && !dn[ti];

	wire quiet = !sv1 && !sv2;
	always_ff @(posedge clk) begin
		// stores
		sv1 <= s_take; sa1 <= s_addr; sd1 <= s_data;
		sv2 <= sv1; so2 <= sa1[2:0]; sd2 <= sd1;
		if (s_take) begin wf[wf_w] <= {s_addr, s_data}; wf_w <= wf_w + 5'd1; end
		// travel
		tv <= l_ok; ti <= hi; to <= l_addr[2:0]; tg <= l_addr[16:3]; tl <= lo[hi];
		if (l_ok) lo[hi] <= {1'b1, l_addr[2:0]};
		if (go_up) up[ti] <= 1'b1;
		if (go_dn) dn[ti] <= 1'b1;
		if (go_up || go_dn) begin pq[pq_w] <= go_up ? tg + 14'd1 : tg - 14'd1; pq_w <= pq_w + 3'd1; end
		// a load that is not here
		if (lr && !hit && l_req) begin dm <= 1'b1; dml <= l_addr[16:3]; end
		// DDR3
		if (!d_busy) begin d_rd <= 1'b0; d_we <= 1'b0; end
		bv <= d_valid && fst == F_DATA; bd <= d_dout; bn <= beat; be_ <= fe; blast <= 1'b0;
		if (sm) fmask[so2] <= 1'b1;
		if (!d_rd && !d_we && wf_n != 6'd0) begin
			d_we <= 1'b1; {d_addr, d_be, d_din} <= {wf[wf_r][40:25], wf[wf_r][24] ? 8'h70 : 8'h07, 8'd0, wf[wf_r][23:0], 8'd0, wf[wf_r][23:0]};
			wf_r <= wf_r + 5'd1;
		end
		wf_n <= wf_n + {5'd0, s_take} - {5'd0, !d_rd && !d_we && wf_n != 6'd0};
		wf_full <= wf_n >= 6'd29;
		case (fst)
			F_IDLE: if (dm) begin fl <= dml; dm <= 1'b0; fst <= F_LOOK; end
			        else if (pq_any) begin fl <= pq[pq_r]; pq_r <= pq_r + 3'd1; fst <= F_LOOK; end
			F_LOOK: if (!sv1) fst <= F_TEST;
			F_TEST: if (hit) fst <= F_IDLE;
			        else if (!quiet) fst <= F_LOOK;
			        else begin
				tag[way] <= fl; val[way] <= 1'b1; lo[way] <= 4'd0; up[way] <= 1'b0; dn[way] <= 1'b0;
				fe <= way; way <= way + 4'd1; filling <= 1'b1; fmask <= 8'd0; beat <= 2'd0; fst <= F_WAIT;
			end
			// everything stored before the line got its place has to be in DDR3; later stores go into the line, too
			F_WAIT: if (wf_n == 6'd0 && !s_take && !d_we && !d_rd) begin d_rd <= 1'b1; d_addr <= {fl, 2'b00}; d_be <= 8'hff; fst <= F_DATA; end
			F_DATA: if (d_valid) begin beat <= beat + 2'd1; if (beat == 2'd3) begin blast <= 1'b1; fst <= F_READ; end end
			F_READ: if (blast) begin filling <= 1'b0; fst <= F_IDLE; end    // the last words are being written
			default: fst <= F_IDLE;
		endcase
		if (rst) begin
			val <= 16'd0; sv1 <= 1'b0; sv2 <= 1'b0; dm <= 1'b0; pq_r <= pq_w; tv <= 1'b0;      // a fetch under way is finished
			if (fst == F_LOOK || fst == F_TEST) fst <= F_IDLE;
		end
	end
	initial begin
		val = 16'd0; sv1 = 1'b0; sv2 = 1'b0; wf_w = 5'd0; wf_r = 5'd0; wf_n = 6'd0; wf_full = 1'b0; fst = F_IDLE; way = 4'd0; filling = 1'b0;
		dm = 1'b0; pq_w = 3'd0; pq_r = 3'd0; d_rd = 1'b0; d_we = 1'b0; bv = 1'b0; lr = 1'b0; tv = 1'b0; blast = 1'b0;
	end
endmodule
