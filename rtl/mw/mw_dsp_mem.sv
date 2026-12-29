// DSP memory system for the Microwave II, as gearmulator's flat memory with the external RAM at $20000 shared by X and Y:
//   P $0000-$0fff, X $000-$7ff, Y $000-$7ff: internal (P is not used above, X/Y reads elsewhere below $20000 give 0)
//   X/Y $20000-$27fff (wavetables) and $80000-$97fff (effects): 128K words of RAM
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
	input  logic [23:0] h_wdata
);
	function automatic logic is_int(input logic [23:0] a); is_int = (a[23:11] == 13'd0); endfunction
	// RAM index of an external address, valid if ram_hit
	function automatic logic ram_hit(input logic [23:0] a); ram_hit = (a[23:15] == 9'h004) || (a >= 24'h080000 && a < 24'h098000); endfunction
	function automatic logic [16:0] ram_idx(input logic [23:0] a); ram_idx = (a[23:15] == 9'h004) ? {2'b00, a[14:0]} : 17'(a - 24'h078000); endfunction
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

	// stores: both spaces have a port of their own
	assign s_ready = 1'b1;
	wire sxe = s_x && s_xext && ram_hit(s_xa);
	wire sye = s_y && s_yext && ram_hit(s_ya);
	wire st_ext = s_x && s_xext || s_y && s_yext;
	// loads wait for a cycle with an external store
	wire lxe = m_rdx && !is_int(m_xa);
	wire lye = m_rdy && !is_int(m_ya);
	assign m_ready = !((lxe || lye) && st_ext);

	logic [23:0] ea_q, eb_q, pa_q, pb_q, xq, yq, xdq;
	ram_tdp #(.AW(17), .DW(24)) ext (
		.clk,
		.we_a(!rst && sxe), .re_a(1'b1), .a_a(sxe ? ram_idx(s_xa) : ram_idx(m_xa)), .d_a(s_xd), .q_a(ea_q),
		.we_b(!rst && sye), .re_b(1'b1), .a_b(sye ? ram_idx(s_ya) : ram_idx(m_ya)), .d_b(s_yd), .q_b(eb_q)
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

	// read source of the next cycle: 0 internal, 1 RAM, 2 pattern/zero (value registered)
	logic [1:0] xsrc, ysrc;
	logic [23:0] xpat, ypat;
	logic dma_y;
	always_ff @(posedge clk) begin
		xsrc <= is_int(m_xa) ? 2'd0 : ram_hit(m_xa) ? 2'd1 : 2'd2;
		ysrc <= is_int(m_ya) ? 2'd0 : ram_hit(m_ya) ? 2'd1 : 2'd2;
		xpat <= win_hit(m_xa) ? pattern(m_xa) : 24'd0;
		ypat <= win_hit(m_ya) ? pattern(m_ya) : 24'd0;
		dma_y <= dma_space;
	end
	assign f_data = pa_q;
	assign p_q = pb_q;
	assign x_q = xsrc == 2'd0 ? xq : xsrc == 2'd1 ? ea_q : xpat;
	assign y_q = ysrc == 2'd0 ? yq : ysrc == 2'd1 ? eb_q : ypat;
	assign dma_rdata = dma_y ? 24'd0 : xdq;
endmodule
