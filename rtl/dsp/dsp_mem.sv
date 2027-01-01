// DSP memory system for the Virus A memory map (as gearmulator):
//   P/X/Y < $20000 : separate internal memories (4K words each, aliased)
//   $20000..$3FFFF : unified external memory (128K words) shared by P, X and Y
//   other addresses read undefined data, writes are ignored (peripherals are handled by the core)
// External memory: port A = program fetch, port B = data (stores have priority over loads).
module dsp_mem (
	input  logic        clk,
	input  logic        rst,

	input  logic        f_req,
	input  logic [23:0] f_addr,
	output logic [23:0] f_data,

	input  logic        m_rdx, m_rdy, m_rdp, m_selx, m_selp,
	input  logic [23:0] m_xa, m_ya, m_pa,
	output logic        m_ready,
	output logic [23:0] x_q, y_q, p_q,

	input  logic        s_x, s_y, s_p,
	input  logic [23:0] s_xa, s_ya, s_pa,
	input  logic [23:0] s_xd, s_yd, s_pd,
	input  logic        s_xext, s_yext, s_pext,
	output logic        s_ready,

	// host load port (while rst)
	input  logic        h_we,
	input  logic [1:0]  h_space,     // 0 = P, 1 = X, 2 = Y
	input  logic [23:0] h_addr,
	input  logic [23:0] h_wdata,

	// listening (pictures): stores and loads, one clock late
	output logic        t_sx, t_sy, t_rd,
	output logic [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra           // t_ra: address of the load
);
	function automatic logic is_ext(input logic [23:0] a); is_ext = (a[23:17] == 7'd1); endfunction
	function automatic logic is_int(input logic [23:0] a); is_int = (a[23:17] == 7'd0); endfunction

	// stores: X and Y both external take two cycles
	wire sxe = s_x && s_xext;
	wire sye = s_y && s_yext;
	wire spe = s_p && s_pext;
	logic s2;
	assign s_ready = !(sxe && sye) || s2;
	always_ff @(posedge clk) s2 <= !rst && sxe && sye && !s2;

	// loads: X and Y both external take two cycles, stores win
	wire st = sxe || sye || spe;
	wire lxe = m_rdx && is_ext(m_xa);
	wire lye = m_rdy && is_ext(m_ya);
	wire lpe = m_rdp && is_ext(m_pa);
	logic l2;                        // X part done
	assign m_ready = !((lxe || lye || lpe) && st) && (!(lxe && lye) || l2);
	always_ff @(posedge clk) l2 <= !rst && lxe && lye && !l2 && !st;

	logic [16:0] eb_a;
	logic [23:0] eb_d, eb_q;
	always_comb begin
		if (st) begin
			eb_a = spe ? s_pa[16:0] : (sxe && !s2) ? s_xa[16:0] : s_ya[16:0];
			eb_d = spe ? s_pd : (sxe && !s2) ? s_xd : s_yd;
		end else begin
			eb_a = m_selp ? m_pa[16:0] : (m_selx && is_ext(m_xa) && !l2) ? m_xa[16:0] : m_ya[16:0];
			eb_d = s_yd;
		end
	end

	logic [23:0] ea_q, pa_q, pb_q, xq, yq;
	ram_tdp #(.AW(17), .DW(24)) ext (
		.clk, .we_a(rst && h_we && is_ext(h_addr)), .re_a(1'b1), .a_a(rst ? h_addr[16:0] : f_addr[16:0]), .d_a(h_wdata), .q_a(ea_q),
		.we_b(st && !rst), .re_b(!st), .a_b(eb_a), .d_b(eb_d), .q_b(eb_q)
	);
	ram_tdp #(.AW(12), .DW(24)) pint (
		.clk, .we_a(1'b0), .re_a(1'b1), .a_a(f_addr[11:0]), .d_a(24'd0), .q_a(pa_q),
		.we_b(rst ? (h_we && h_space == 2'd0 && is_int(h_addr)) : (s_p && is_int(s_pa))), .re_b(1'b1),
		.a_b(rst ? h_addr[11:0] : s_p ? s_pa[11:0] : m_pa[11:0]), .d_b(rst ? h_wdata : s_pd), .q_b(pb_q)
	);
	ram_sdp #(.AW(12), .DW(24)) xint (
		.clk, .we(rst ? (h_we && h_space == 2'd1 && is_int(h_addr)) : (s_x && is_int(s_xa))),
		.wa(rst ? h_addr[11:0] : s_xa[11:0]), .wd(rst ? h_wdata : s_xd), .re(1'b1), .ra(m_xa[11:0]), .q(xq)
	);
	ram_sdp #(.AW(12), .DW(24)) yint (
		.clk, .we(rst ? (h_we && h_space == 2'd2 && is_int(h_addr)) : (s_y && is_int(s_ya))),
		.wa(rst ? h_addr[11:0] : s_ya[11:0]), .wd(rst ? h_wdata : s_yd), .re(1'b1), .ra(m_ya[11:0]), .q(yq)
	);

	logic fe, xe, ye, pe, xc;
	logic [23:0] cap;
	always_ff @(posedge clk) begin
		fe <= is_ext(f_addr);        // always reading: the core only uses the data of cycles with f_req
		xe <= lxe; ye <= lye; pe <= lpe;
		xc <= l2;                    // X was read in the cycle before
		if (l2) cap <= eb_q;
	end
	assign f_data = fe ? ea_q : pa_q;
	assign x_q = xc ? cap : xe ? eb_q : xq;
	assign y_q = ye ? eb_q : yq;
	assign p_q = pe ? eb_q : pb_q;
	logic rd_q; logic [23:0] ra_q;
	always_ff @(posedge clk) begin
		t_sx <= s_x && s_ready && !rst; t_sy <= s_y && s_ready && !rst; rd_q <= m_rdx && m_ready; t_rd <= rd_q;
		t_xa <= s_xa; t_xd <= s_xd; t_ya <= s_ya; t_yd <= s_yd; t_xq <= x_q; ra_q <= m_xa; t_ra <= ra_q;
	end
endmodule
