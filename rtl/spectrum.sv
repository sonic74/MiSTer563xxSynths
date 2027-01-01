// Spectrum analyzer: 2048 point radix 2 FFT (Hann window) of L+R, started once per video frame.
// 96 logarithmic columns, log magnitude in 0.75 dB steps, falling bars and peak marks.
module spectrum #(parameter bit FS40K = 1'b0) (     // sample rate for the frequency columns: 46875 Hz or 40 kHz
	input  logic        clk,
	input  logic        strobe,             // audio sample
	input  logic signed [15:0] l, r,
	input  logic        start,              // once per video frame
	input  logic [6:0]  col,                // read port for the display, one clock later
	output logic [7:0]  bar, peak
);
	(* ramstyle = "M10K" *) logic [35:0] tw [1024];     // {cos, sin}
	`include "spectrum_tab.svh"
	function automatic logic [9:0] cb(input logic [6:0] c); cb = FS40K ? col_bin40(c) : col_bin(c); endfunction
	logic [9:0]  tw_a; logic [35:0] tw_q;
	always_ff @(posedge clk) tw_q <= tw[tw_a];
	wire signed [17:0] wc = tw_q[35:18], ws = tw_q[17:0];

	// ring buffer of the last 2048 samples
	(* ramstyle = "M10K" *) logic signed [15:0] sb [2048];
	logic [10:0] sb_wp, sb_ra; logic signed [15:0] sb_q;
	wire signed [16:0] mono = l + r;
	always_ff @(posedge clk) begin
		if (strobe) begin sb[sb_wp] <= mono[16:1]; sb_wp <= sb_wp + 11'd1; end
		sb_q <= sb[sb_ra];
	end

	// work memory {re, im}
	logic        we; logic [10:0] aa, ab; logic [53:0] da, db, qa, qb;
	ram_tdp #(.AW(11), .DW(54)) work (.clk, .we_a(we), .re_a(1'b1), .a_a(aa), .d_a(da), .q_a(qa),
	                                  .we_b(we && st != LOAD && !(st == FFT && stage == 4'd0 && n == 12'd0 && ph == 3'd0)), .re_b(1'b1), .a_b(ab), .d_b(db), .q_b(qb));

	function automatic logic [10:0] rev11(input logic [10:0] v); for (int i = 0; i < 11; i++) rev11[i] = v[10 - i]; endfunction

	typedef enum logic [1:0] {IDLE, LOAD, FFT, COLS} st_t;
	st_t st;
	logic [2:0]  ph;
	logic [11:0] n;
	logic [3:0]  stage;
	logic [10:0] base;
	logic signed [26:0] are, aim, bre, bim, tre, tim;
	logic signed [44:0] p0, p1, p2, p3;
	logic signed [18:0] win;
	logic signed [34:0] wp_;
	wire [10:0] lowm = (11'd1 << stage) - 11'd1;
	wire [10:0] k    = n[10:0];
	wire [10:0] top  = ((k & ~lowm) << 1) | (k & lowm);

	// column evaluation
	logic [6:0]  c; logic [9:0] bin, bend;
	logic [26:0] ma, mi; logic [27:0] mag; logic [7:0] lg, best;
	// bars and peaks in block RAM: port A for the calculation (c is stable long before the values are used), port B for the display
	logic        bw; logic [7:0] barc, peakc, nb;
	function automatic logic [7:0] log8(input logic [27:0] m);          // 8 * log2(m), linear between the octaves
		logic [4:0] e; logic [27:0] s;
		e = 5'd0;
		for (int i = 0; i < 28; i++) if (m[i]) e = 5'(i);
		s = m << (5'd27 - e);
		log8 = {e, s[26:24]};
	endfunction
	wire [7:0] val = (best > 8'd48) ? best - 8'd48 : 8'd0;              // display range
	wire [7:0] fall = (barc > 8'd3) ? barc - 8'd3 : 8'd0;
	wire [7:0] pfall = (peakc != 8'd0) ? peakc - 8'd1 : 8'd0;
	wire [7:0] nbar = (val > fall) ? val : fall;
	assign bw = st == COLS && ph == 3'd7;
	ram_tdp #(.AW(7), .DW(16)) levels (.clk, .we_a(bw), .re_a(1'b1), .a_a(c), .d_a({nb, (nb > pfall) ? nb : pfall}), .q_a({barc, peakc}),
	                                   .we_b(1'b0), .re_b(1'b1), .a_b(col), .d_b(16'd0), .q_b({bar, peak}));

	always_ff @(posedge clk) begin
		we <= 1'b0;
		ph <= ph + 3'd1;
		case (st)
			IDLE: begin ph <= 3'd0; n <= 12'd0; if (start) begin st <= LOAD; base <= sb_wp; end end
			LOAD: case (ph)                                             // windowed samples in bit reversed order
				3'd0: begin sb_ra <= base + k; tw_a <= k[9:0]; end
				3'd2: win <= k[10] ? (19'sd131072 + wc) : (19'sd131072 - wc);     // 1 - cos, 0..2 (16 bit fraction after >>1)
				3'd3: wp_ <= sb_q * win;
				3'd4: begin we <= 1'b1; aa <= rev11(k); ab <= rev11(k) ^ 11'd1; da <= {27'(wp_ >>> 18), 27'd0}; end
				3'd5: begin                                             // port B must not write here
					ph <= 3'd0; n <= n + 12'd1;
					if (k == 11'd2047) begin n <= 12'd0; stage <= 4'd0; st <= FFT; end
				end
				default: ;
			endcase
			FFT: case (ph)
				3'd0: begin aa <= top; ab <= top | (11'd1 << stage); tw_a <= 10'((k & lowm) << (4'd10 - stage)); end
				3'd2: begin {are, aim} <= qa; {bre, bim} <= qb; end
				3'd3: begin p0 <= bre * wc; p1 <= bim * ws; p2 <= bim * wc; p3 <= bre * ws; end
				3'd4: begin tre <= 27'((p0 + p1) >>> 17); tim <= 27'((p2 - p3) >>> 17); end
				3'd5: begin we <= 1'b1; da <= {are + tre, aim + tim}; db <= {are - tre, aim - tim}; end
				3'd6: begin
					ph <= 3'd0; n <= n + 12'd1;
					if (k == 11'd1023) begin
						n <= 12'd0; stage <= stage + 4'd1;
						if (stage == 4'd10) begin st <= COLS; c <= 7'd0; bin <= cb(7'd0); bend <= cb(7'd1); best <= 8'd0; end
					end
				end
				default: ;
			endcase
			COLS: case (ph)
				3'd0: aa <= {1'b0, bin};
				3'd2: begin ma <= qa[53] ? -qa[53:27] : qa[53:27]; mi <= qa[26] ? -qa[26:0] : qa[26:0]; end
				3'd3: mag <= (ma > mi) ? ma + (mi >> 2) + (mi >> 3) : mi + (ma >> 2) + (ma >> 3);
				3'd4: lg <= log8(mag);
				3'd5: begin
					if (lg > best) best <= lg;
					bin <= bin + 10'd1;
					if (bin + 10'd1 < bend) ph <= 3'd0;
				end
				3'd6: nb <= nbar;
				3'd7: begin
					ph <= 3'd0; best <= 8'd0; c <= c + 7'd1; bin <= cb(c + 7'd1); bend <= cb(c + 7'd2);
					if (c == 7'd95) st <= IDLE;
				end
				default: ;
			endcase
		endcase
		if (st == LOAD) db <= 54'd0;
	end
	initial begin st = IDLE; sb_wp = 11'd0; we = 1'b0; end
endmodule
