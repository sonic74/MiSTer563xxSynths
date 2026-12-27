// DSP56300 core helper package
// Semantics follow gearmulator's dsp56kEmu interpreter (reference model used for co-simulation).
package dsp56k_pkg;

	// SR bits
	localparam SR_C  = 0;
	localparam SR_V  = 1;
	localparam SR_Z  = 2;
	localparam SR_N  = 3;
	localparam SR_U  = 4;
	localparam SR_E  = 5;
	localparam SR_L  = 6;
	localparam SR_S  = 7;
	localparam SR_I0 = 8;
	localparam SR_I1 = 9;
	localparam SR_S0 = 10;
	localparam SR_S1 = 11;
	localparam SR_SC = 12;
	localparam SR_DM = 13;
	localparam SR_LF = 15;
	localparam SR_FV = 16;
	localparam SR_SA = 17;
	localparam SR_CE = 19;
	localparam SR_SM = 20;
	localparam SR_RM = 21;

	// condition code evaluation (cccc field)
	function automatic logic cond(input logic [3:0] cccc, input logic [7:0] ccr);
		logic c, v, z, n, u, e, l;
		c = ccr[0]; v = ccr[1]; z = ccr[2]; n = ccr[3]; u = ccr[4]; e = ccr[5]; l = ccr[6];
		case (cccc)
			4'h0: cond = !c;                 // CC/HS
			4'h1: cond = (n == v);           // GE
			4'h2: cond = !z;                 // NE
			4'h3: cond = !n;                 // PL
			4'h4: cond = !(z == 1'b0 && (u | e)); // NN -> !(NN) ... see below
			4'h5: cond = !e;                 // EC
			4'h6: cond = !l;                 // LC
			4'h7: cond = (!z && (n == v));   // GT
			4'h8: cond = c;                  // CS/LO
			4'h9: cond = (n != v);           // LT
			4'hA: cond = z;                  // EQ
			4'hB: cond = n;                  // MI
			4'hC: cond = (z || !(u | e));    // NR
			4'hD: cond = e;                  // ES
			4'hE: cond = l;                  // LS
			default: cond = (z || (n != v)); // LE
		endcase
		// cccc=4 is NN: not normalized = !Z & (U|E)
		if (cccc == 4'h4) cond = (!z && (u | e));
	endfunction

	// 24 bit bit reverse
	function automatic logic [23:0] rev24(input logic [23:0] v);
		for (int i = 0; i < 24; i++) rev24[i] = v[23-i];
	endfunction

	// smear bits to the right (calcModuloMask)
	function automatic logic [23:0] smear24(input logic [23:0] v);
		logic [23:0] m;
		m = v;
		m = m | (m >> 1);
		m = m | (m >> 2);
		m = m | (m >> 4);
		m = m | (m >> 8);
		m = m | (m >> 16);
		smear24 = m;
	endfunction

	// address modifier mode, derived from Mn when written
	// mode: 0 linear, 1 modulo, 2 bit reverse, 3 multiple wrap around
	function automatic logic [1:0] m_mode(input logic [23:0] m);
		if (m[15:0] == 16'hffff)      m_mode = 2'd0;
		else if (m[15:0] == 16'h0000) m_mode = 2'd2;
		else if (m[15:0] <= 16'h7fff) m_mode = 2'd1;
		else                          m_mode = 2'd3;
	endfunction

	function automatic logic [23:0] m_mask(input logic [23:0] m);
		if (m[15:0] == 16'hffff)      m_mask = 24'hffffff;
		else if (m[15:0] == 16'h0000) m_mask = 24'h000000;
		else if (m[15:0] <= 16'h7fff) m_mask = smear24(m);
		else                          m_mask = {10'd0, m[13:0]};
	endfunction

	// three operand additions with explicit carry save stage (one LUT level + one carry chain)
	function automatic logic [23:0] add3_24(input logic [23:0] a, input logic [23:0] b, input logic [23:0] c);
		logic [23:0] m;
		m = (a & b) | (a & c) | (b & c);
		add3_24 = (a ^ b ^ c) + {m[22:0], 1'b0};
	endfunction
	function automatic logic [25:0] add3_26(input logic [25:0] a, input logic [25:0] b, input logic [25:0] c);
		logic [25:0] m;
		m = (a & b) | (a & c) | (b & c);
		add3_26 = (a ^ b ^ c) + {m[24:0], 1'b0};
	endfunction
	function automatic logic [56:0] add3_57(input logic [56:0] a, input logic [56:0] b, input logic [56:0] c);
		logic [56:0] m;
		m = (a & b) | (a & c) | (b & c);
		add3_57 = (a ^ b ^ c) + {m[55:0], 1'b0};
	endfunction

	// AGU address register update: r +/- n with modifier. Sum, both wrapped sums and the bound checks are
	// computed in parallel. mp = m+1 (add) or m+2 (sub), mn = ~m (add) or ~m+1 (sub), precomputed per register.
	function automatic logic [23:0] agu_upd(input logic [23:0] r, input logic [23:0] n, input logic sub,
	                                        input logic [1:0] mode, input logic [23:0] mask,
	                                        input logic [23:0] mp, input logic [23:0] mn);
		logic [23:0] nx, sum, sump, summ;
		logic [25:0] lo, hi, nxs, rl;
		logic wrap;
		nx   = n ^ {24{sub}};
		nxs  = {{2{nx[23]}}, nx};
		rl   = {2'b00, r & mask};
		sum  = add3_24(r, nx, {23'd0, sub});
		sump = add3_24(r, nx, mp);
		summ = add3_24(r, nx, mn);
		lo   = add3_26(rl, nxs, {25'd0, sub});      // offset in the buffer, negative: below the lower bound
		hi   = add3_26(rl, nxs, {2'b11, mn});       // offset - m - 1, not negative: above the upper bound
		wrap = |(n & mask);
		case (mode)
			2'd0:    agu_upd = sum;
			2'd1:    agu_upd = (wrap && lo[25]) ? sump : (wrap && !hi[25]) ? summ : sum;
			2'd2:    agu_upd = rev24(rev24(r) + (rev24(n) ^ {24{sub}}) + {23'd0, sub});
			default: agu_upd = (r & ~mask) | (sum & mask);
		endcase
	endfunction

	// data shifter / limiter: accumulator -> 24 bit bus. returns {limited, value}
	function automatic logic [24:0] limit24(input logic [55:0] acc, input logic s1, input logic s0);
		logic [55:0] sc;
		logic signed [55:0] v;
		if (s1) begin
			// scale up; if bits 55 and 54 differ the value saturates with its own sign
			if (acc[55] != acc[54]) sc = acc[55] ? 56'h80000000000000 : 56'h7fffffffffffff;
			else                    sc = {acc[54:0], 1'b0};
		end else if (s0) begin
			sc = {acc[55], acc[55:1]};
		end else begin
			sc = acc;
		end
		v = sc;
		// fits into 48 bit if bits 55..47 are all equal
		if (sc[55:47] == 9'h000 || sc[55:47] == 9'h1ff) limit24 = {1'b0, sc[47:24]};
		else if (sc[55])                               limit24 = {1'b1, 24'h800000};
		else                                           limit24 = {1'b1, 24'h7fffff};
	endfunction

	// limiter for 48 bit long moves (A/B in L moves). returns {limited, value48}
	function automatic logic [48:0] limit48(input logic [55:0] acc, input logic s1, input logic s0);
		logic [55:0] sc;
		if (s1) begin
			if (acc[55] != acc[54]) sc = acc[55] ? 56'h80000000000000 : 56'h7fffffffffffff;
			else                    sc = {acc[54:0], 1'b0};
		end else if (s0) begin
			sc = {acc[55], acc[55:1]};
		end else begin
			sc = acc;
		end
		if (sc[55:47] == 9'h000 || sc[55:47] == 9'h1ff) limit48 = {1'b0, sc[47:0]};
		else if (sc[55])                               limit48 = {1'b1, 48'h800000000000};
		else                                           limit48 = {1'b1, 48'h7fffffffffff};
	endfunction

	// E flag: integer portion not all ones / all zeros
	function automatic logic flag_e(input logic [55:0] d, input logic s1, input logic s0);
		logic [8:0] ip;
		if (s0 && !s1)      begin flag_e = !(d[55:48] == 8'h00 || d[55:48] == 8'hff); end
		else if (s1 && !s0) begin flag_e = !(d[55:46] == 10'h000 || d[55:46] == 10'h3ff); end
		else                begin flag_e = !(d[55:47] == 9'h000 || d[55:47] == 9'h1ff); end
	endfunction

	// U flag: unnormalized
	function automatic logic flag_u(input logic [55:0] d, input logic s1, input logic s0);
		if (s0 && !s1)      flag_u = (d[48] == d[47]);
		else if (s1 && !s0) flag_u = (d[46] == d[45]);
		else                flag_u = (d[47] == d[46]);
	endfunction

endpackage
