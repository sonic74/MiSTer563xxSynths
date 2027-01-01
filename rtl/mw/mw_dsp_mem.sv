// DSP memory system for the Microwave II, as gearmulator's flat memory with the external RAM at $20000 shared by X and Y:
//   P $0000-$0fff, X $000-$7ff, Y $000-$7ff: internal (P is not used above, X/Y reads elsewhere below $20000 give 0)
//   X/Y $20000-$3ffff (wavetables, 8 banks of $4000: in single mode every new sound gets the next one): 128K x 8 bits (23-16) and a flag
//   "low 16 bits are 0"; otherwise they read as the test pattern
//   (below), the only other values the firmware writes there
//   X/Y $80000-$97fff (effects): 96K words of RAM in DDR3 (mw_fx_mem)
//   the rest of the four windows that the firmware tests at boot ($20000-$5ffff, $80000-$9ffff, $400000-$400fff) answers with the
//   test pattern ($789123 + n * $10305 for the n-th word of a window): the test passes and later reads of words the firmware never
//   wrote again give what the emulator has there. All other addresses read 0, writes to them are ignored.
// External RAM: two ports, one per data space, so X and Y can be accessed in the same cycle. Stores win over loads.
module mw_dsp_mem (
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

	// DMA: internal X/Y
	input  logic        dma_rd,
	input  logic        dma_wr,
	input  logic        dma_space,
	input  logic [23:0] dma_addr,
	input  logic [23:0] dma_wdata,
	output logic        dma_ack,
	output logic [23:0] dma_rdata,

	// host load port (while rst)
	input  logic        h_we,
	input  logic [1:0]  h_space,     // 0 = P, 1 = X, 2 = Y
	input  logic [23:0] h_addr,
	input  logic [23:0] h_wdata,

	// for the picture of the wavetables, see mw_table_view
	output logic        wv_we, output logic [16:0] wv_a, output logic [7:0] wv_d,
	output logic        rs_we, output logic [4:0]  rs_k, output logic [8:0] rs_w,
	output logic        lv_we, output logic [3:0]  lv_n, output logic [1:0] lv_c,

	// DDR3 for the effects, see mw_fx_mem
	input  logic        fx_busy,
	output logic        fx_rd, fx_we,
	output logic [16:1] fx_addr,
	output logic [63:0] fx_din,
	output logic [7:0]  fx_be,
	input  logic [63:0] fx_dout,
	input  logic        fx_valid
);
	function automatic logic is_int(input logic [23:0] a); is_int = (a[23:11] == 13'd0); endfunction
	// external RAM: waves $20000-$3ffff, effects $80000-$97fff
	function automatic logic is_wave(input logic [23:0] a); is_wave = a[23:17] == 7'h01; endfunction
	function automatic logic is_fx(input logic [23:0] a); is_fx = a[23:17] == 7'h04 && a[16:15] != 2'd3; endfunction
	// test pattern windows
	function automatic logic win_hit(input logic [23:0] a);
		win_hit = (a >= 24'h020000 && a < 24'h060000) || (a >= 24'h080000 && a < 24'h0a0000) || (a >= 24'h400000 && a < 24'h401000);
	endfunction
	function automatic logic [23:0] win_base(input logic [23:0] a);
		win_base = a[23:22] != 2'd0 ? 24'h400000 : a[19] ? 24'h080000 : a[18] ? 24'h040000 : 24'h020000;
	endfunction
	function automatic logic [23:0] pattern(input logic [23:0] a);
		logic [23:0] n;
		n = a - win_base(a) + 24'd1;
		pattern = 24'h789123 + 24'(n * 24'h010305);
	endfunction

	// stores: waves: both spaces have a port of their own; effects: one after the other
	wire sxe = s_x && s_xext && is_wave(s_xa);
	wire sye = s_y && s_yext && is_wave(s_ya);
	wire sxf = s_x && s_xext && is_fx(s_xa);
	wire syf = s_y && s_yext && is_fx(s_ya);
	logic s2, fs_ok;                       // X part done
	assign s_ready = !(sxf || syf) || (fs_ok && (!(sxf && syf) || s2));
	always_ff @(posedge clk) s2 <= !rst && sxf && syf && (s2 ? !fs_ok : fs_ok);
	wire st_ext = s_x && s_xext || s_y && s_yext;
	// loads wait for a cycle with an external store
	wire lxe = m_rdx && !is_int(m_xa);
	wire lye = m_rdy && !is_int(m_ya);
	wire lxf = m_rdx && is_fx(m_xa);
	wire lyf = m_rdy && is_fx(m_ya);
	logic l2, fl_ok; logic [23:0] fl_q, cap;
	assign m_ready = !((lxe || lye) && st_ext) && (!(lxf || lyf) || (fl_ok && (!(lxf && lyf) || l2)));
	wire  fl_x = m_selx && is_fx(m_xa) && !l2;      // from registers only (timing)
	always_ff @(posedge clk) l2 <= !rst && lxf && lyf && (l2 ? !m_ready : fl_ok);
	logic xc, l2q;                         // X was read before Y
	always_ff @(posedge clk) begin xc <= l2; l2q <= l2; if (l2 && !l2q) cap <= fl_q; end
	mw_fx_mem fx (
		.clk, .rst,
		.l_req((lxf || lyf) && !st_ext), .l_addr(fl_x ? m_xa[16:0] : m_ya[16:0]), .l_ok(fl_ok), .l_q(fl_q),
		.s_req(!rst && (sxf || syf)), .s_addr(sxf && !s2 ? s_xa[16:0] : s_ya[16:0]), .s_data(sxf && !s2 ? s_xd : s_yd), .s_ok(fs_ok),
		.d_busy(fx_busy), .d_rd(fx_rd), .d_we(fx_we), .d_addr(fx_addr), .d_din(fx_din), .d_be(fx_be), .d_dout(fx_dout), .d_valid(fx_valid)
	);

	// what the picture needs, everything registered
	logic [8:0] lastw;
	wire  [23:0] lvd = s_xd ^ 24'h800000;
	wire  [23:0] lva = s_xa - 24'h134;
	wire  [23:0] rsa = s_ya - 24'h00c;
	always_ff @(posedge clk) begin
		wv_we <= !rst && (sxe || sye); wv_a <= sye ? s_ya[16:0] : s_xa[16:0]; wv_d <= sye ? s_yd[23:16] : s_xd[23:16];
		if (m_rdy && is_wave(m_ya)) lastw <= m_ya[16:8];
		rs_we <= !rst && s_y && rsa < 24'd20; rs_k <= rsa[4:0]; rs_w <= lastw;
		lv_we <= !rst && s_x && lva < 24'd40 && lva[1:0] == 2'd0; lv_n <= lva[5:2]; lv_c <= lvd[23:20] != 4'd0 ? 2'd3 : lvd[19:18] != 2'd0 ? 2'd2 : {1'b0, lvd[17:15] != 3'd0};   // 1/16, 1/64, 1/512
	end

	logic [23:0] pa_q, pb_q, xq, yq, xdq;
	logic [8:0]  wa_q, wb_q;
	wire [23:0] axa = sxe ? s_xa : m_xa;       // port A: X, port B: Y
	wire [23:0] aya = sye ? s_ya : m_ya;
	ram_tdp #(.AW(17), .DW(9)) wave (
		.clk,
		.we_a(!rst && sxe), .re_a(1'b1), .a_a(axa[16:0]), .d_a({s_xd[23:16], s_xd[15:0] == 16'd0}), .q_a(wa_q),
		.we_b(!rst && sye), .re_b(1'b1), .a_b(aya[16:0]), .d_b({s_yd[23:16], s_yd[15:0] == 16'd0}), .q_b(wb_q)
	);
	ram_tdp #(.AW(12), .DW(24)) pint (
		.clk, .we_a(1'b0), .re_a(1'b1), .a_a(f_addr[11:0]), .d_a(24'd0), .q_a(pa_q),
		.we_b(rst ? (h_we && h_space == 2'd0 && h_addr[23:12] == 12'd0) : (s_p && s_pa[23:12] == 12'd0)), .re_b(1'b1),
		.a_b(rst ? h_addr[11:0] : s_p ? s_pa[11:0] : m_pa[11:0]), .d_b(rst ? h_wdata : s_pd), .q_b(pb_q)
	);
	// X: core and DMA write through the same port into two copies, the second one is read by the DMA
	wire xs_core = s_x && is_int(s_xa);
	wire xs_dma  = dma_wr && !dma_space && !xs_core && !rst;
	wire xwe = rst ? (h_we && h_space == 2'd1 && is_int(h_addr)) : (xs_core || (xs_dma && is_int(dma_addr)));
	wire [10:0] xwa = rst ? h_addr[10:0] : xs_core ? s_xa[10:0] : dma_addr[10:0];
	wire [23:0] xwd = rst ? h_wdata : xs_core ? s_xd : dma_wdata;
	ram_sdp #(.AW(11), .DW(24)) xint (.clk, .we(xwe), .wa(xwa), .wd(xwd), .re(1'b1), .ra(m_xa[10:0]), .q(xq));
	ram_sdp #(.AW(11), .DW(24)) xdma (.clk, .we(xwe), .wa(xwa), .wd(xwd), .re(1'b1), .ra(dma_addr[10:0]), .q(xdq));
	wire ys_core = s_y && is_int(s_ya);
	wire ys_dma  = dma_wr && dma_space && !ys_core && !rst;
	ram_sdp #(.AW(11), .DW(24)) yint (
		.clk, .we(rst ? (h_we && h_space == 2'd2 && is_int(h_addr)) : (ys_core || (ys_dma && is_int(dma_addr)))),
		.wa(rst ? h_addr[10:0] : ys_core ? s_ya[10:0] : dma_addr[10:0]), .wd(rst ? h_wdata : ys_core ? s_yd : dma_wdata),
		.re(1'b1), .ra(m_ya[10:0]), .q(yq)
	);
	assign dma_ack = dma_rd || (dma_wr && (dma_space ? ys_dma : xs_dma));

	// read source of the next cycle: 0 internal, 1 waves, 2 pattern/zero (value registered), 3 effects
	logic [1:0] xsrc, ysrc;
	logic [23:0] xpat, ypat;
	logic dma_y;
	always_ff @(posedge clk) begin
		xsrc <= is_int(m_xa) ? 2'd0 : is_wave(m_xa) ? 2'd1 : is_fx(m_xa) ? 2'd3 : 2'd2;
		ysrc <= is_int(m_ya) ? 2'd0 : is_wave(m_ya) ? 2'd1 : is_fx(m_ya) ? 2'd3 : 2'd2;
		xpat <= win_hit(m_xa) ? pattern(m_xa) : 24'd0;
		ypat <= win_hit(m_ya) ? pattern(m_ya) : 24'd0;
		dma_y <= dma_space;
	end
	assign f_data = pa_q;
	assign p_q = pb_q;
	// waves: the low 16 bits are 0 or those of the test pattern (xpat holds the pattern of the address)
	assign x_q = xsrc == 2'd0 ? xq : xsrc == 2'd1 ? {wa_q[8:1], wa_q[0] ? 16'd0 : xpat[15:0]} : xsrc == 2'd3 ? (xc ? cap : fl_q) : xpat;
	assign y_q = ysrc == 2'd0 ? yq : ysrc == 2'd1 ? {wb_q[8:1], wb_q[0] ? 16'd0 : ypat[15:0]} : ysrc == 2'd3 ? fl_q : ypat;
	assign dma_rdata = dma_y ? 24'd0 : xdq;
endmodule
