// DSP56300 core (56303 subset used by the Virus A firmware), pipelined for Cyclone V.
//
//  F   fetch address -> program RAM -> register (F2) -> predecode -> instruction queue; predicts loop ends
//  D   decode into a micro-op (dsp56k_uop.svh)
//      jumps, calls and returns (return address stack) and conditional jumps (2 bit counters)
//  A   address generation (speculative R file), branch target
//  M   data memory request; unconditional jumps/returns redirect the fetch here
//  X1  read data arrives; operand fetch; multiply
//  X2  accumulate, moves, flags, branches: single commit point of all architectural state
//
// Condition codes E U N Z are derived from the last ALU result one cycle later (sr is always up to date).
// Semantics follow gearmulator's dsp56kEmu interpreter (verified in lockstep, sim/cosim).

module dsp56k_core
	import dsp56k_pkg::*;
#(
	parameter bit EMU_COMPAT = 1'b1,  // 1: long interrupts block all interrupts until RTI (like gearmulator)
	parameter bit MW_MAP = 1'b0       // memory map: 0 = Virus A (shared external memory $20000-$3ffff), 1 = Microwave II (shared X/Y from $20000 up)
)(
	input  logic        clk,
	input  logic        rst,
	input  logic [23:0] reset_pc,

	// program fetch (data valid the cycle after f_req)
	output logic        f_req,
	output logic [23:0] f_addr,
	input  logic [23:0] f_data,

	// data reads: request in M, m_ready = request (all parts) completes this cycle, data valid the cycle after
	output logic        m_rdx, m_rdy, m_rdp,
	output logic        m_selx, m_selp,           // wanted ports without hazard gating (address mux select)
	output logic [23:0] m_xa, m_ya, m_pa,
	input  logic        m_ready,
	input  logic [23:0] x_q, y_q, p_q,

	// data writes (X2), s_ready = completes this cycle
	output logic        s_x, s_y, s_p,
	output logic [23:0] s_xa, s_ya, s_pa,
	output logic [23:0] s_xd, s_yd, s_pd,
	output logic        s_xext, s_yext, s_pext,   // address is in external memory
	input  logic        s_ready,

	// peripherals: read address in X1 (combinational data), strobes at commit
	output logic        io_rspace,
	output logic [6:0]  io_raddr,
	input  logic [23:0] io_rdata,
	output logic        io_rd,
	output logic        io_wr,
	output logic        io_space,
	output logic [6:0]  io_addr,
	output logic [23:0] io_wdata,

	// interrupts
	input  logic        irq_pending,
	input  logic [1:0]  irq_level,
	input  logic [7:0]  irq_vector,
	output logic        irq_ack,
	output logic [7:0]  irq_ack_vector,

	// debug
	input  logic        dbg_hold,
	output logic        dbg_retire,
	output logic [23:0] dbg_retire_pc,
	output logic        dbg_retire_int,
	output logic [23:0] dbg_retire_ir,
	output logic        dbg_unimpl,
	output logic        dbg_x1_io, dbg_x1_tag, dbg_x2_exec,  // co-simulation: X1 needs peripheral data, X2 holds a counted instruction
	output logic [23:0] dbg_x1_pc,
	output logic        dbg_in_long             // a long interrupt runs (until its RTI)
);

`include "dsp56k_dec.svh"
`include "dsp56k_uop.svh"

	//==============================================================================================
	// architectural state
	//==============================================================================================
	logic [23:0] x0, x1, y0, y1;
	logic [55:0] ra, rb;
	logic [23:0] rr [8];              // committed
	logic [23:0] rs [8];              // speculative (used by the AGU)
	logic [23:0] rn [8];
	logic [23:0] rm [8];
	logic [1:0]  rmode [8];
	logic [23:0] rmask [8];
	logic [23:0] rmp1 [8], rmp2 [8], rmn0 [8], rmn1 [8];   // m+1, m+2, ~m, ~m+1
	logic        rm_dirty;            // rmode/rmask are updated one cycle after rm
	logic [23:0] sr_r, sr;            // sr = sr_r with the pending condition codes applied
	logic [1:0]  fpend;               // pending flags: 0 none, 1 arithmetic, 2 logic
	logic [55:0] fres;
	logic [23:0] omr, sp, sz, la, lc, vba, ep;
	logic [4:0]  sc;
	logic [23:0] ssh [16];
	logic [23:0] ssl [16];
	// registered copies of the top stack entries (valid one cycle after a stack change, see stk_wait)
	logic [23:0] t0h, t0l, t1h, t1l, t2h;
	logic        stk_dirty, la_dirty;
	logic [23:0] npc;

	wire [3:0] spi = sp[3:0];

	always_comb begin
		sr = sr_r;
		if (fpend == 2'd1) begin
			sr[SR_E] = flag_e(fres, sr_r[SR_S1], sr_r[SR_S0]);
			sr[SR_U] = flag_u(fres, sr_r[SR_S1], sr_r[SR_S0]);
			sr[SR_N] = fres[55];
			sr[SR_Z] = (fres == 56'd0);
		end else if (fpend == 2'd2) begin
			sr[SR_N] = fres[47];
			sr[SR_Z] = (fres[47:24] == 24'd0);
		end
	end

	//==============================================================================================
	// pipeline registers and control
	//==============================================================================================
	uop_t ua, um, u1, u2;             // micro-ops in A, M, X1, X2
	logic va, vm, v1v, v2v;
	logic [23:0] ua_ret;              // predicted return address of an RTS in A
	logic [23:0] m_eax, m_eay, m_eap, m_seq;
	logic [23:0] x1_eax, x1_eay, x1_eap, x1_seq;
	logic [23:0] x2_eax, x2_eay, x2_eap, x2_seq, x2_last;
	logic        x1_iox, x1_ioy, x2_iox, x2_ioy;
	logic        m_early_done;

	logic        commit;              // X2 instruction completes
	logic        flush;               // kill everything younger than X2
	logic [23:0] npc_n;
	logic        early;               // M stage redirect
	logic        d_go, a_go, m_go, x1_go;
	logic        rep_active;          // D stage replicates the queue head
	logic [23:0] rep_cnt;
	logic        rep_busy;            // from REP commit until the last repetition commits
	logic        wait_state, in_long_int, int_block;
	logic [1:0]  int_left;            // vector words not yet committed
	logic        int_take;
	logic [1:0]  int_lvl;
	logic        rs_sync;
	logic        loop_exit, push;
	logic [23:0] v1val, v2val, rdf;
	logic [23:0] m_nr0, m_nr1, x1_nr0, x1_nr1, x2_nr0, x2_nr1;

	//==============================================================================================
	// F: fetch and queue
	//==============================================================================================
	logic [23:0] fpc;
	logic        f_inflight, f_itag, f_ilp;
	logic [23:0] f_ipc;
	logic [1:0]  int_fcnt;
	logic [23:0] iq_w [4], iq_pc [4];
	logic        iq_tag [4], iq_lp [4], iq_l2 [4];
	np_op_t      iq_op [4];
	logic        f2_v, f2_tag, f2_lp;       // second fetch stage
	logic [23:0] f2_w, f2_pc;
	np_op_t      f2_op, f1_op;              // predecoded in front of the F2 register: the rest of D has the whole clock (timing)
	logic        f2_len2;
	logic [2:0]  iq_cnt;
	logic        iq_fp [4];               // fetch continued at the predicted target behind this word
	logic [23:0] iq_t [4];                // predicted return address (RTS)
	// jump prediction in F2
	logic        f2_ext, f2_absj, f2_absjsr;   // f2_w is an extension word / of an absolute JMP / JSR
	logic        fp_take, fp_push, fp_pop;
	// branch history: 256 two bit counters, indexed by the address of the jump, read while the word is fetched
	(* ramstyle = "MLAB, no_rw_check" *) logic [1:0] bht [256];
	logic [1:0]  f2_bh, iq_bh [4];
	logic        f2_cj, f2_cjsr;              // f2_w is the target of a conditional jump / call predicted as taken
	initial for (int i = 0; i < 256; i++) bht[i] = 2'd1;
	logic [23:0] fp_tgt;
	logic [23:0] ras [8];
	logic [2:0]  ras_sp, ras_csp;         // next free entry: speculative, committed
	wire         f2_ok = f2_v && !f2_tag && !rep_active;
	always_comb begin
		fp_take = 1'b0; fp_push = 1'b0; fp_pop = 1'b0; fp_tgt = f2_w;
		if (f2_ok) begin
			if (f2_ext) begin
				fp_take = f2_absj || f2_absjsr || f2_cj; fp_push = f2_absjsr || (f2_cj && f2_cjsr);
			end else if (f2_w[23:12] == 12'h0c0 || f2_w[23:12] == 12'h0d0) begin       // JMP xxx, JSR xxx
				fp_take = 1'b1; fp_push = f2_w[16]; fp_tgt = {12'd0, f2_w[11:0]};
			end else if (f2_w[23:10] == 14'b00000101000011 || f2_w[23:10] == 14'b00000101000010) begin   // BRA xxx, BSR xxx
				fp_take = !f2_w[5]; fp_push = !f2_w[10]; fp_tgt = f2_pc + {{15{f2_w[9]}}, f2_w[9:6], f2_w[4:0]};
			end else if (f2_w[23:17] == 7'b0000111) begin                              // Jcc xxx, JScc xxx
				fp_take = f2_bh[1]; fp_push = f2_bh[1] && f2_w[16]; fp_tgt = {12'd0, f2_w[11:0]};
			end else if (f2_w[23:16] == 8'h05 && !f2_w[11] && !f2_w[5]) begin          // Bcc xxx, BScc xxx
				fp_take = f2_bh[1]; fp_push = f2_bh[1] && !f2_w[10]; fp_tgt = f2_pc + {{15{f2_w[9]}}, f2_w[9:6], f2_w[4:0]};
			end else if (f2_w == 24'h00000c) begin                                     // RTS
				fp_take = 1'b1; fp_pop = 1'b1; fp_tgt = ras[ras_sp - 3'd1];
			end
		end
	end
	logic [23:0] lc_s, ls_s;          // speculative loop count, loop start
	logic        lc_sync;             // take the committed loop count
	wire  [23:0] lc_e = lc_sync ? lc : lc_s;
	wire         f_loop = sr_r[SR_LF] && (fpc == la) && (int_fcnt == 2'd0) && (sr_r[SR_FV] || (|lc_e[23:1]));

	assign f_req  = (iq_cnt + {2'b0, f_inflight} + {2'b0, f2_v}) < 3'd4 || (d_go && !rep_active);
	assign f_addr = fpc;

	// the decoder sees the word arriving from F2 if the queue does not hold it yet
	wire         byp0 = (iq_cnt == 3'd0), byp1 = (iq_cnt <= 3'd1);
	wire [23:0]  q0_w = byp0 ? f2_w : iq_w[0];
	wire [23:0]  q1_w = byp1 ? f2_w : iq_w[1];
	np_op_t      q0_op;
	assign q0_op = byp0 ? f2_op : iq_op[0];
	wire d_len2  = byp0 ? f2_len2 : iq_l2[0];
	wire d_avail = byp0 ? (f2_v && !f2_len2) : (!iq_l2[0] || !byp1 || f2_v);
	wire q1_fp   = byp1 ? fp_take : iq_fp[1];
	wire q0_fp   = byp0 ? fp_take : iq_fp[0];
	uop_t ud;
	always_comb begin
		ud = decode(q0_w, q1_w, byp0 ? f2_pc : iq_pc[0], d_len2, q0_op);
		ud.tag  = byp0 ? f2_tag : iq_tag[0];
		ud.rep  = rep_active && (rep_cnt > 24'd1);
		ud.pred = (d_len2 ? (byp1 ? f2_lp : iq_lp[1]) : (byp0 ? f2_lp : iq_lp[0])) && !ud.rep;
		ud.replast = rep_active;
		ud.bh = byp0 ? f2_bh : iq_bh[0];
		ud.fpred = d_len2 ? q1_fp : q0_fp;
	end
	assign f1_op = np_decode(f_data);
	assign d_go = d_avail && (!va || a_go);

	always_ff @(posedge clk) begin
		logic [2:0] cnt;
		begin
			// append the arriving word, then remove what D consumes (blocking temporaries)
			logic [4:0][23:0] nw, npc_q, nt;
			logic [4:0] ntag, nlp, nl2, nfp;
			logic [4:0][1:0] nbh;
			np_op_t nop [5];
			logic [1:0] use_;
			for (int i = 0; i < 5; i++) begin
				logic h;
				h = (i[2:0] == iq_cnt);
				nw[i]    = (h || i == 4) ? f2_w : iq_w[i % 4];
				npc_q[i] = (h || i == 4) ? f2_pc : iq_pc[i % 4];
				nt[i]    = (h || i == 4) ? fp_tgt : iq_t[i % 4];
				ntag[i]  = (h || i == 4) ? f2_tag : iq_tag[i % 4];
				nlp[i]   = (h || i == 4) ? f2_lp : iq_lp[i % 4];
				nl2[i]   = (h || i == 4) ? f2_len2 : iq_l2[i % 4];
				nfp[i]   = (h || i == 4) ? fp_take : iq_fp[i % 4];
				nbh[i]   = (h || i == 4) ? f2_bh : iq_bh[i % 4];
				nop[i]   = (h || i == 4) ? f2_op : iq_op[i % 4];
			end
			use_ = (d_go && !(rep_active && rep_cnt > 24'd1)) ? (d_len2 ? 2'd2 : 2'd1) : 2'd0;
			for (int i = 0; i < 4; i++) begin
				logic [2:0] j;
				j = 3'(i) + {1'b0, use_};
				if (j > 3'd4) j = 3'd4;
				iq_w[i] <= nw[j]; iq_pc[i] <= npc_q[j]; iq_t[i] <= nt[j]; iq_tag[i] <= ntag[j];
				iq_lp[i] <= nlp[j]; iq_l2[i] <= nl2[j]; iq_fp[i] <= nfp[j]; iq_op[i] <= nop[j]; iq_bh[i] <= nbh[j];
			end
			cnt = iq_cnt + {2'b0, f2_v} - {1'b0, use_};
			if (f2_v) begin
				f2_ext    <= !f2_ext && f2_len2;
				f2_absj   <= !f2_ext && (f2_w == 24'h0af080);
				f2_absjsr <= !f2_ext && (f2_w == 24'h0bf080);
				f2_cj     <= !f2_ext && f2_bh[1] && is_cjabs(f2_w, f2_op);
				f2_cjsr   <= f2_w[16];       // $0B....: jump to subroutine variants
			end
		end
		f2_bh <= bht[f_ipc[7:0]];
		if (commit && (u2.cls == C_JCC || u2.cls == C_BT))
			bht[u2.pc[7:0]] <= taken ? ((u2.bh == 2'd3) ? 2'd3 : u2.bh + 2'd1) : ((u2.bh == 2'd0) ? 2'd0 : u2.bh - 2'd1);
		f2_v <= f_inflight; f2_w <= f_data; f2_op <= f1_op; f2_len2 <= is_len2(f_data, f1_op); f2_pc <= f_ipc; f2_tag <= f_itag; f2_lp <= f_ilp;
		iq_cnt <= cnt;
		f_inflight <= f_req;
		f_ipc <= fpc; f_itag <= (int_fcnt != 2'd0); f_ilp <= f_loop;
		if (f_req) begin
			fpc <= (int_fcnt == 2'd1) ? npc : f_loop ? ls_s : fpc + 24'd1;
			if (int_fcnt != 2'd0) int_fcnt <= int_fcnt - 2'd1;
			lc_s <= (f_loop && !sr_r[SR_FV]) ? lc_e - 24'd1 : lc_e;
			lc_sync <= 1'b0;
		end
		if (fp_push) begin ras[ras_sp] <= f2_pc + 24'd1; ras_sp <= ras_sp + 3'd1; end
		if (fp_pop) ras_sp <= ras_sp - 3'd1;
		// drop the word that is being read and the one requested now
		if (fp_take) begin f2_v <= 1'b0; f_inflight <= 1'b0; fpc <= fp_tgt; f2_ext <= 1'b0; int_fcnt <= 2'd0; end
		if (d_go && rep_active) begin
			rep_cnt <= rep_cnt - 24'd1;
			if (rep_cnt <= 24'd1) rep_active <= 1'b0;
		end

		// committed return stack level, calls that were not predicted are pushed here
		if (commit && push) begin ras_csp <= ras_csp + 3'd1; if (!u2.fpred) ras[ras_csp] <= u2.tag ? npc : x2_seq; end
		if (commit && (u2.cls == C_RTS || u2.cls == C_RTI)) ras_csp <= ras_csp - 3'd1;
		if (early) begin f2_ext <= 1'b0; iq_cnt <= 3'd0; f_inflight <= 1'b0; f2_v <= 1'b0; fpc <= m_eap; int_fcnt <= 2'd0; end
		if (flush) begin f2_ext <= 1'b0;
			ras_sp <= (commit && push) ? ras_csp + 3'd1 : (commit && (u2.cls == C_RTS || u2.cls == C_RTI)) ? ras_csp - 3'd1 : ras_csp;
			iq_cnt <= 3'd0; f_inflight <= 1'b0; f2_v <= 1'b0; fpc <= npc_n; int_fcnt <= 2'd0; rep_active <= 1'b0; end
		if (flush || (commit && loop_exit)) lc_sync <= 1'b1;
		if (commit && u2.cls == C_REP) begin rep_active <= (v1alt != 24'd0); rep_cnt <= v1alt; end
		if (int_take) begin fpc <= {vba[23:8], 8'd0} + {16'd0, irq_vector}; int_fcnt <= 2'd2; end
		if (rst) begin
			iq_cnt <= 3'd0; f_inflight <= 1'b0; f2_v <= 1'b0; fpc <= reset_pc; int_fcnt <= 2'd0; rep_active <= 1'b0; lc_sync <= 1'b1;
			f2_ext <= 1'b0; ras_sp <= 3'd0; ras_csp <= 3'd0;
		end
	end

	//==============================================================================================
	// A: address generation
	//==============================================================================================
	logic [23:0] a_off0, a_off1, a_nr0, a_nr1, a_eax, a_eay, a_eap, a_tgt, a_seq;
	logic        a_haz;
	logic [23:0] wmall;
	always_comb begin
		a_off0 = (ua.o0 == 2'd1) ? rn[ua.r0] : (ua.o0 == 2'd2) ? ua.abs : 24'd1;
		a_off1 = ua.o1 ? rn[ua.r1] : 24'd1;
		a_nr0  = agu_upd(rs[ua.r0], a_off0, ua.sub0, rmode[ua.r0], rmask[ua.r0],
		                 ua.sub0 ? rmp2[ua.r0] : rmp1[ua.r0], ua.sub0 ? rmn1[ua.r0] : rmn0[ua.r0]);
		a_nr1  = agu_upd(rs[ua.r1], a_off1, ua.sub1, rmode[ua.r1], rmask[ua.r1],
		                 ua.sub1 ? rmp2[ua.r1] : rmp1[ua.r1], ua.sub1 ? rmn1[ua.r1] : rmn0[ua.r1]);
		a_eax  = (ua.ea0 == 2'd0) ? ua.abs : (ua.ea0 == 2'd1) ? rs[ua.r0] : a_nr0;
		a_eay  = ua.xy ? rs[ua.r1] : a_eax;
		a_seq  = ua.pc + (ua.len2 ? 24'd2 : 24'd1);
		a_tgt  = ua.pc + ((ua.psel == P_PCEXT) ? ua.ext : (ua.psel == P_PCR) ? rs[ua.r0] : ua.abs);
		case (ua.psel)
			P_EA:    a_eap = a_eax;
			P_ABS:   a_eap = ua.abs;
			P_EXT:   a_eap = ua.ext;
			P_SSH:   a_eap = ua.fpred ? ua_ret : t0h;      // return address: predicted (checked at commit) or from the stack
			default: a_eap = a_tgt;
		endcase
		wmall = (vm ? um.wm : 24'd0) | (v1v ? u1.wm : 24'd0) | (v2v ? u2.wm : 24'd0);
		a_haz = (ua.need0 && (wmall[{2'b00, ua.r0}] || wmall[{2'b10, ua.r0}] || (wmall[{2'b01, ua.r0}] && ua.o0 == 2'd1)))
		      || (ua.need1 && (wmall[{2'b00, ua.r1}] || wmall[{2'b10, ua.r1}] || (wmall[{2'b01, ua.r1}] && ua.o1))) || rm_dirty
		      || (ua.psel == P_SSH && !ua.fpred && (stk_dirty || la_dirty || (vm && um.stk) || (v1v && u1.stk) || (v2v && u2.stk)));
	end
	assign a_go = va && !a_haz && !early && (!vm || m_go);

	//==============================================================================================
	// M: memory request, early redirect
	//==============================================================================================
	// load after store: wait until the store has been written. X, Y and P are separate below $20000 and share the
	// external memory above (bit 17).
	// Microwave: everything from $20000 up is one memory for X and Y (P is not used there), compare all address bits
	function automatic logic same(input logic v, input logic [23:0] st, input logic [23:0] ld, input logic space_eq);
		if (MW_MAP) same = v && (st == ld) && (space_eq || ld[23:17] != 7'd0);
		else        same = v && (st[17:0] == ld[17:0]) && (space_eq || ld[17]);
	endfunction
	function automatic logic st_hit(input logic v, input uop_t u, input logic [23:0] ax, input logic [23:0] ay, input logic [23:0] ap,
	                               input logic [23:0] ld, input logic [1:0] sp_);
		st_hit = same(v && u.stx, ax, ld, sp_ == 2'd0) || same(v && u.sty, ay, ld, sp_ == 2'd1) || same(v && u.stp, ap, ld, sp_ == 2'd2);
	endfunction
	logic m_haz;
	always_comb begin
		m_haz = 1'b0;
		if (um.rdx && (st_hit(v1v, u1, x1_eax, x1_eay, x1_eap, m_eax, 2'd0) || st_hit(v2v, u2, x2_eax, x2_eay, x2_eap, m_eax, 2'd0))) m_haz = 1'b1;
		if (um.rdy && (st_hit(v1v, u1, x1_eax, x1_eay, x1_eap, m_eay, 2'd1) || st_hit(v2v, u2, x2_eax, x2_eay, x2_eap, m_eay, 2'd1))) m_haz = 1'b1;
		if (um.rdp && (st_hit(v1v, u1, x1_eax, x1_eay, x1_eap, m_eap, 2'd2) || st_hit(v2v, u2, x2_eax, x2_eay, x2_eap, m_eap, 2'd2))) m_haz = 1'b1;
	end
	wire m_req = vm && !m_haz && (!v1v || x1_go);
	assign m_rdx = m_req && um.rdx; assign m_rdy = m_req && um.rdy; assign m_rdp = m_req && um.rdp;
	assign m_selx = um.rdx; assign m_selp = um.rdp;
	assign m_xa = m_eax; assign m_ya = m_eay; assign m_pa = m_eap;
	assign m_go = m_req && m_ready;
	assign early = vm && um.early && !um.fpred && !um.tag && !m_early_done;

	//==============================================================================================
	// X1: read data, operand fetch with forwarding, multiply
	//==============================================================================================
	logic        x1_fresh;
	logic [23:0] hx, hy, hp;
	logic [23:0] mxd, myd;            // data for X2
	logic [23:0] x1xq, x1yq, x1pq;
	logic [23:0] op_r [4];            // forwarded x0 x1 y0 y1 (fast sources, multiplier)
	logic [23:0] ob_r [4];            // the same including accumulator sources (adder operand only)
	logic [23:0] mxr, myr;            // registered read data (X2)
	logic signed [49:0] prod;
	logic [55:0] opb;
	logic [3:0]  fw_slow;             // X2 writes this register from a source that is not forwarded
	logic        x1_haz, io_wr_q;

	assign io_rspace = u1.ioe ? u1.iosp : !(u1.rdx && x1_iox);
	assign io_raddr  = u1.ioe ? u1.ioa : (u1.rdx && x1_iox) ? x1_eax[6:0] : x1_eay[6:0];
	wire x1_io = u1.iord || (u1.rdx && x1_iox) || (u1.rdy && x1_ioy);
	wire x2_io = u2.iord || u2.iowr || ((u2.rdx || u2.stx) && x2_iox) || ((u2.rdy || u2.sty) && x2_ioy);

	wire v1fast = (u2.v1 == V_MX || u2.v1 == V_MY || u2.v1 == V_IMM) && (u2.bop == 2'd0);
	wire v1slow = (u2.v1 == V_EAP) || (u2.bop != 2'd0) || u2.slowv;
	wire [23:0] v1b = (u2.v1 == V_RD) ? rdf : v1f;
	wire [23:0] v1f = (u2.v1 == V_MX) ? mxr : (u2.v1 == V_MY) ? myr : u2.abs;
	always_comb begin
		x1xq = x1_fresh ? x_q : hx;
		x1yq = x1_fresh ? y_q : hy;
		x1pq = x1_fresh ? p_q : hp;
		mxd = u1.rdp ? x1pq : ((u1.iord && !u1.rdx) || (u1.rdx && x1_iox)) ? io_rdata : x1xq;
		myd = (u1.rdy && x1_ioy) ? io_rdata : x1yq;
		op_r[0] = x0; op_r[1] = x1; op_r[2] = y0; op_r[3] = y1;
		fw_slow = 4'd0;
		ob_r = op_r;
		for (int i = 0; i < 4; i++) begin
			if (v2v && u2.w1 && u2.w1i == {4'b0001, i[1:0]}) begin op_r[i] = v1f; ob_r[i] = v1b; fw_slow[i] = u1.mul ? !v1fast : v1slow; end
			if (v2v && u2.w2 && u2.w2i == {4'b0001, i[1:0]}) begin op_r[i] = myr; ob_r[i] = v2val; fw_slow[i] = u1.mul && (u2.v2 != W_MY); end
		end
		x1_haz = (|(fw_slow & u1.xuse)) || (x1_io && ((v2v && x2_io) || io_wr_q || io_rd));
	end
	wire [23:0] ma = op_r[u1.m1];
	wire [23:0] mb = u1.m2[2] ? u1.abs : op_r[u1.m2[1:0]];
	wire signed [24:0] mas = {!u1.u1 && ma[23], ma};
	wire signed [24:0] mbs = {!u1.u2 && mb[23], mb};
	wire [23:0] brv = ob_r[u1.br];
	assign x1_go = v1v && !x1_haz && (!v2v || commit) && !dbg_hold && !wait_state;

	//==============================================================================================
	// X2: value ports
	//==============================================================================================
	logic [24:0] lim_a, lim_b;
	logic [48:0] lla, llb;
	assign lim_a = limit24(ra, sr_r[SR_S1], sr_r[SR_S0]);
	assign lim_b = limit24(rb, sr_r[SR_S1], sr_r[SR_S0]);
	assign lla = limit48(ra, sr_r[SR_S1], sr_r[SR_S0]);
	assign llb = limit48(rb, sr_r[SR_S1], sr_r[SR_S0]);

	logic [23:0] rdv, rdv_q, v1raw;
	logic        bit_v, bit_d;
	logic [23:0] v1alt;
	always_comb begin
		case (u2.s1)
			6'h00, 6'h04: rdv = x0;
			6'h01, 6'h05: rdv = x1;
			6'h02, 6'h06: rdv = y0;
			6'h03, 6'h07: rdv = y1;
			6'h08: rdv = ra[23:0];
			6'h09: rdv = rb[23:0];
			6'h0a: rdv = {{16{ra[55]}}, ra[55:48]};
			6'h0b: rdv = {{16{rb[55]}}, rb[55:48]};
			6'h0c: rdv = ra[47:24];
			6'h0d: rdv = rb[47:24];
			6'h0e: rdv = lim_a[23:0];
			6'h0f: rdv = lim_b[23:0];
			6'h2a: rdv = ep;
			6'h30: rdv = vba;
			6'h31: rdv = {19'd0, sc};
			6'h38: rdv = sz;
			6'h39: rdv = sr;
			6'h3a: rdv = omr;
			6'h3b: rdv = sp;
			6'h3c: rdv = t0h;
			6'h3d: rdv = t0l;
			6'h3e: rdv = la;
			6'h3f: rdv = lc;
			default: case (u2.s1[5:3])
				3'b010: rdv = rr[u2.s1[2:0]];
				3'b011: rdv = rn[u2.s1[2:0]];
				3'b100: rdv = rm[u2.s1[2:0]];
				default: rdv = 24'hbadbad;
			endcase
		endcase
		case (u2.s1[3:0])
			4'h0, 4'h4: rdf = x0;
			4'h1, 4'h5: rdf = x1;
			4'h2, 4'h6: rdf = y0;
			4'h3, 4'h7: rdf = y1;
			4'h8: rdf = ra[23:0];
			4'h9: rdf = rb[23:0];
			4'ha: rdf = {{16{ra[55]}}, ra[55:48]};
			4'hb: rdf = {{16{rb[55]}}, rb[55:48]};
			4'hc: rdf = ra[47:24];
			4'hd: rdf = rb[47:24];
			4'he: rdf = lim_a[23:0];
			default: rdf = lim_b[23:0];
		endcase
		// slow sources and all bit operations: result is computed in the first cycle and registered
		v1raw = (u2.v1 == V_MX) ? mxr : (u2.v1 == V_MY) ? myr : rdv;
		bit_d = v1raw[u2.ir[4:0]];
		if (u2.bop != 2'd0) v1raw[u2.ir[4:0]] = (u2.bop == 2'd2) || (u2.bop == 2'd3 && !bit_d);
		// v1alt: no path from the accumulators in the same cycle, used for all control registers
		case (u2.v1)
			V_MX:    v1alt = mxr;
			V_MY:    v1alt = myr;
			V_IMM:   v1alt = u2.abs;
			V_EAP:   v1alt = x2_eap;
			default: v1alt = rdv_q;
		endcase
		if (u2.slowv) v1alt = rdv_q;
		v1val = (u2.v1 == V_RD && !u2.slowv) ? rdf : v1alt;
		case (u2.v2)
			W_LA:  v2val = lim_a[23:0];
			W_LB:  v2val = lim_b[23:0];
			W_X0:  v2val = x0;
			W_Y0:  v2val = y0;
			W_Y1:  v2val = y1;
			W_A0:  v2val = ra[23:0];
			W_B0:  v2val = rb[23:0];
			W_LA0: v2val = lla[23:0];
			W_LB0: v2val = llb[23:0];
			default: v2val = myr;
		endcase
	end
	wire lim_hit = (u2.v1 == V_RD && u2.side && ((u2.s1 == 6'h0e && lim_a[24]) || (u2.s1 == 6'h0f && lim_b[24])))
	            || (u2.v2act && (((u2.v2 == W_LA || u2.v2 == W_LA0) && lim_a[24]) || ((u2.v2 == W_LB || u2.v2 == W_LB0) && lim_b[24])));

	//==============================================================================================
	// X2: ALU
	//==============================================================================================
	wire [55:0] dv = u2.d ? rb : ra;
	wire [55:0] ov = u2.d ? ra : rb;
	wire [55:0] pv = {{5{prod[49]}}, prod, 1'b0};
	wire [55:0] bv = u2.mul ? pv : (u2.bo ? ov : opb);
	wire        cok = cond(u2.cc, sr[7:0]);

	logic [55:0] ad_a, ad_b, ad_k, r_raw, r_rnd, r_add, r_neg, res;
	logic [56:0] ad_s;
	logic        s1f, s0f, add_c, add_v, res_c, res_v, a_cnv;
	logic [23:0] w24;
	logic        awe;

	// slow unit (3 cycles)
	logic [1:0]  ph;
	logic [55:0] sl_d, sl_s, sl_res;
	logic [23:0] sl_ctl;
	logic [7:0]  sl_ccr;
	logic        sl_c, sl_v, sl_we, sl_z, sl_n;
	logic [1:0]  sl_nr;               // NORM: 1 = R+1, 2 = R-1
	wire         is_slow = (u2.au == AU_SLOW);

	always_comb begin
		s1f = sr_r[SR_S1]; s0f = sr_r[SR_S0];
		ad_a = u2.ause ? dv : 56'd0;
		ad_b = u2.sub ? ~bv : bv;
		ad_k = 56'd0;
		ad_k[0] = u2.sub;
		if (u2.rnd) begin ad_k[22] = s1f; ad_k[23] = !s1f && !s0f; ad_k[24] = !s1f && s0f; end
		ad_s  = add3_57({1'b0, ad_a}, {1'b0, ad_b}, {1'b0, ad_k});
		r_raw = ad_a + ad_b + {55'd0, u2.sub};
		// rounding: clear the bits below the rounding position, convergent rounding clears one more on a tie
		r_rnd = ad_s[55:0];
		a_cnv = !sr_r[SR_RM];
		if (s1f) begin
			if (a_cnv && r_rnd[22:0] == 23'd0) r_rnd[23] = 1'b0;
			r_rnd[22:0] = 23'd0;
		end else if (s0f) begin
			if (a_cnv && r_rnd[24:0] == 25'd0) r_rnd[25] = 1'b0;
			r_rnd[24:0] = 25'd0;
		end else begin
			if (a_cnv && r_rnd[23:0] == 24'd0) r_rnd[24] = 1'b0;
			r_rnd[23:0] = 24'd0;
		end
		r_add = u2.rnd ? r_rnd : ad_s[55:0];
		add_c = ad_s[56] ^ u2.sub;
		add_v = u2.rnd ? (!r_raw[55] && ad_s[55]) : ((ad_a[55] == ad_b[55]) && (r_raw[55] != ad_a[55]));
		r_neg = 56'd0 - dv;

		w24 = 24'd0; res = dv; res_c = sr_r[SR_C]; res_v = 1'b0;
		case (u2.au)
			AU_ADD: begin res = r_add; res_c = add_c; res_v = add_v; end
			AU_NEG: begin res = r_neg; res_v = dv[55] && r_neg[55]; end
			AU_ABS: begin res = dv[55] ? r_neg : dv; res_v = dv[55] && r_neg[55]; end
			AU_LOG: begin
				case (u2.fn)
					3'd0: w24 = dv[47:24] & opb[47:24];
					3'd1: w24 = dv[47:24] | opb[47:24];
					3'd2: w24 = dv[47:24] ^ opb[47:24];
					default: w24 = ~dv[47:24];
				endcase
				res = {dv[55:48], w24, dv[23:0]};
			end
			AU_SH: case (u2.fn)
				3'd0: begin res = {dv[55], dv[55:1]}; res_c = dv[0]; end
				3'd1: begin res = {dv[54:0], 1'b0}; res_c = dv[55]; res_v = dv[55] ^ dv[54]; end
				3'd2: begin res = {dv[55:48], 1'b0, dv[47:25], dv[23:0]}; res_c = dv[24]; end
				3'd3: begin res = {dv[55:48], dv[46:24], 1'b0, dv[23:0]}; res_c = dv[47]; end
				3'd4: begin res = {dv[55:48], sr_r[SR_C], dv[47:25], dv[23:0]}; res_c = dv[24]; end
				default: begin res = {dv[55:48], dv[46:24], sr_r[SR_C], dv[23:0]}; res_c = dv[47]; end
			endcase
			AU_TFR: res = u2.bo ? ov : opb;
			AU_TST: res = dv;
			default: begin res = sl_res; res_c = sl_c; res_v = sl_v; end
		endcase
		awe = u2.awe && (!u2.acond || cok) && (!is_slow || sl_we);
	end

	// slow unit, phase 1 computation on registered operands
	logic [55:0] sm_res, sm_m, sm_h;
	logic [56:0] sm_t;
	logic        sm_c, sm_v, sm_we;
	logic [1:0]  sm_nr;
	logic [5:0]  sm_n, sm_w;
	logic [23:0] sm_w24;
	logic        ge;
	always_comb begin
		sm_res = sl_d; sm_c = sl_ccr[SR_C]; sm_v = 1'b0; sm_we = 1'b1; sm_nr = 2'd0;
		sm_t = 57'd0; sm_m = 56'd0; sm_w24 = 24'd0; ge = 1'b0;
		sm_h = {sl_d[55], sl_d[55:1]};
		sm_n = sl_ctl[5:0]; sm_w = sl_ctl[17:12];
		case (u2.sl)
			SL_ADDL: begin sm_t = {1'b0, sl_d[54:0], 1'b0} + {1'b0, sl_s}; sm_res = sm_t[55:0]; sm_c = sm_t[56];
				sm_v = (sl_d[55] ^ sl_d[54]) | ((sm_t[55] ^ sl_d[54]) & (sm_t[55] ^ sl_s[55])); end
			SL_ADDR: begin sm_t = {1'b0, sm_h} + {1'b0, sl_s}; sm_res = sm_t[55:0]; sm_c = sm_t[56];
				sm_v = (sm_h[55] == sl_s[55]) && (sm_t[55] != sm_h[55]); end
			SL_SUBL: begin sm_res = {sl_d[54:0], 1'b0} - sl_s; sm_v = sl_d[55] != sm_res[55]; sm_c = sm_v; end
			SL_SUBR: begin sm_res = sm_h - sl_s; sm_c = sl_d[55] != sm_res[55]; sm_v = sl_ccr[SR_V]; end
			SL_ADC: begin sm_t = {1'b0, sl_d} + {1'b0, sl_s} + {56'd0, sl_ccr[SR_C]}; sm_res = sm_t[55:0]; sm_c = sm_t[56];
				sm_v = (sm_t[55] ^ sl_d[55]) & (sm_t[55] ^ sl_s[55]); end
			SL_SBC: begin sm_t = {1'b0, sl_d} - {1'b0, sl_s} - {56'd0, sl_ccr[SR_C]}; sm_res = sm_t[55:0]; sm_c = sm_t[56];
				sm_v = (sl_d[55] ^ sl_s[55]) & (sm_t[55] ^ sl_d[55]); end
			// d = B, s = A
			SL_MAX: begin ge = ($signed(sl_s) >= $signed(sl_d)); sm_we = ge; sm_res = sl_s; sm_c = !ge; sm_v = sl_ccr[SR_V]; end
			SL_MAXM, SL_CMPM: begin
				sm_m = sl_d[55] ? 56'd0 - sl_d : sl_d;
				sm_h = sl_s[55] ? 56'd0 - sl_s : sl_s;
				if (u2.sl == SL_MAXM) begin ge = (sm_h >= sm_m); sm_we = ge; sm_res = sl_s; sm_c = !ge; sm_v = sl_ccr[SR_V]; end
				else begin sm_t = {1'b0, sm_m} - {1'b0, sm_h}; sm_res = sm_t[55:0]; sm_c = sm_t[56]; end
			end
			SL_ASL: begin
				sm_t = {1'b0, sl_s} << sm_n;
				sm_res = sm_t[55:0]; sm_c = (sm_n != 6'd0) && sm_t[56];
				sm_m = (sm_n > 6'd55) ? 56'hffffffffffffff : (sm_n == 6'd0) ? 56'd0 : ~(56'hffffffffffffff >> (sm_n + 6'd1));
				if (sm_n == 6'd55) sm_m = 56'hffffffffffffff;
				sm_v = ((sl_s & sm_m) != sm_m) && ((sl_s & sm_m) != 56'd0);
			end
			SL_ASR: begin
				sm_t = $signed({sl_s, 1'b0}) >>> sm_n;
				sm_res = sm_t[56:1]; sm_c = (sm_n != 6'd0) && sm_t[0];
			end
			SL_LSL: begin {sm_c, sm_w24} = {1'b0, sl_d[47:24]} << sm_n[4:0]; if (sm_n[4:0] == 5'd0) sm_c = 1'b0;
				sm_res = {sl_d[55:48], sm_w24, sl_d[23:0]}; end
			SL_LSR: begin {sm_w24, sm_c} = {sl_d[47:24], 1'b0} >> sm_n[4:0]; if (sm_n[4:0] == 5'd0) sm_c = 1'b0;
				sm_res = {sl_d[55:48], sm_w24, sl_d[23:0]}; end
			SL_DIV: begin
				sm_h = {sl_d[54:0], sl_ccr[SR_C]};
				if (sl_d[55] != sl_s[47]) sm_res = sm_h + {sl_s[55:24], 24'd0};
				else                      sm_res = sm_h - {sl_s[55:24], 24'd0};
				sm_c = !sm_res[55]; sm_v = sl_d[55] != sl_d[54];
			end
			SL_NORM: begin
				sm_we = 1'b0; sm_v = sl_ccr[SR_V];
				if (sl_ccr[SR_E]) begin sm_we = 1'b1; sm_res = sm_h; sm_nr = 2'd1; sm_v = 1'b0; end
				else if (sl_ccr[SR_U] && !sl_ccr[SR_Z]) begin sm_we = 1'b1; sm_res = {sl_d[54:0], 1'b0}; sm_nr = 2'd2; sm_v = sl_d[55] ^ sl_d[54]; end
			end
			SL_CMPU: begin sm_c = sl_s[47:0] > sl_d[47:0]; sm_we = 1'b0; end
			SL_EXT, SL_EXTU: begin
				sm_m = (sm_w == 6'd0) ? 56'd0 : ~(56'hffffffffffffff << sm_w);
				sm_h = sl_s >> sm_n;
				sm_res = sm_h & sm_m; sm_c = 1'b0;
				if (u2.sl == SL_EXT && sm_w != 6'd0 && sm_h[sm_w - 6'd1]) sm_res = sm_h | ~sm_m;
			end
			SL_INS: begin    // sl_d = destination, sl_s = field in the low bits
				sm_m = (sm_w == 6'd0) ? 56'd0 : (sm_w >= 6'd56) ? 56'hffffffffffffff : ~(56'hffffffffffffff << sm_w);
				sm_res = (sl_d & ~(sm_m << sm_n)) | ((sl_s & sm_m) << sm_n); sm_c = 1'b0;
			end
			default: begin // DMAC (sl_s = product)
				sm_h = {{24{sl_d[55]}}, sl_d[55:24]};
				sm_res = u2.sub ? sm_h - sl_s : sm_h + sl_s;
				sm_v = (sm_h[55] == (sl_s[55] ^ u2.sub)) && (sm_res[55] != sm_h[55]) && (sl_s != 56'd0);
			end
		endcase
	end

	function automatic logic [23:0] sss24(input logic [2:0] s);
		case (s)
			3'd2: sss24 = ra[47:24];
			3'd3: sss24 = rb[47:24];
			3'd4: sss24 = x0;
			3'd5: sss24 = y0;
			3'd6: sss24 = x1;
			3'd7: sss24 = y1;
			default: sss24 = 24'd0;
		endcase
	endfunction

	always_ff @(posedge clk) begin
		if (v2v && is_slow && !commit) ph <= ph + 2'd1; else ph <= 2'd0;
		if (rst) ph <= 2'd0;
		// phase 0: operands
		sl_ccr <= sr[7:0];
		sl_d <= dv;
		case (u2.sl)
			SL_ASL, SL_ASR: sl_s <= ((u2.ir[16:8] == 9'h01e) ? u2.ir[4] : u2.ir[7]) ? rb : ra;
			SL_EXT, SL_EXTU: sl_s <= u2.ir[4] ? rb : ra;
			SL_INS: sl_s <= {32'd0, (u2.ir[6:4] == 3'd2) ? ra[23:0] : (u2.ir[6:4] == 3'd3) ? rb[23:0] : sss24(u2.ir[6:4])};
			default: sl_s <= bv;
		endcase
		case (u2.sl)
			SL_ASL, SL_ASR: sl_ctl <= (u2.ir[9]) ? sss24(u2.ir[3:1]) : {18'd0, u2.ir[6:1]};
			SL_LSL, SL_LSR: sl_ctl <= (u2.ir[7]) ? {19'd0, u2.ir[5:1]} : sss24(u2.ir[3:1]);
			default: sl_ctl <= u2.len2 ? u2.ext : sss24(u2.ir[3:1]);
		endcase
		// phase 1: result
		sl_res <= sm_res; sl_c <= sm_c; sl_v <= sm_v; sl_we <= sm_we; sl_nr <= sm_nr;
		sl_z <= (sl_s[47:0] == sl_d[47:0]); sl_n <= sm_c;
	end

	//==============================================================================================
	// X2: program flow
	//==============================================================================================
	logic e_at_la, loop_back, loop_end, taken, fok;
	logic is_rts, x2_at_la;
	// wait for the registered stack copies / LA compare after a change without a flush
	wire stk_wait = la_dirty || (stk_dirty && (u2.stk || x2_at_la));
	logic v_ph;    // second cycle of a slow source operand read
	always_ff @(posedge clk) begin rdv_q <= v1raw; bit_v <= bit_d; v_ph <= !rst && v2v && u2.slowv && !stk_wait && !commit; end
	wire x2_ready = (!is_slow || ph == 2'd2) && (!u2.slowv || v_ph);
	assign commit = v2v && s_ready && x2_ready && !stk_wait;
	always_comb begin
		is_rts  = (u2.cls == C_RTS);
		e_at_la = x2_at_la;
		case (u2.cls)
			C_JMP:   taken = 1'b1;
			C_JCC, C_BRK: taken = cok;
			C_BT:    taken = (bit_v == u2.want);
			C_RTS, C_RTI: taken = 1'b1;
			C_DO:    taken = (v1alt == 24'd0) && !sr_r[SR_SC];
			default: taken = 1'b0;
		endcase
		loop_end  = !u2.tag && !u2.rep && sr_r[SR_LF] && (u2.cls != C_ENDDO) && (u2.cls != C_BRK)
		            && e_at_la && !taken;
		loop_exit = loop_end && !sr_r[SR_FV] && !(|lc[23:1]);
		loop_back = loop_end && !loop_exit;

		npc_n = x2_seq;
		if (u2.tag && !taken) npc_n = npc;
		else if (loop_back) npc_n = t0h;
		else if (is_rts || u2.cls == C_RTI) npc_n = t0h;
		else if (u2.cls == C_BRK && taken) npc_n = la + 24'd1;
		else if (u2.cls == C_DO && taken) npc_n = x2_eap + 24'd1;
		else if (taken) npc_n = x2_eap;
		if (!commit) npc_n = npc;

		// is the already fetched stream the right continuation?
		fok = 1'b1;
		if (u2.tag) fok = !taken;
		else case (u2.cls)
			C_JMP:   fok = 1'b1;
			C_RTS:   fok = x2_rtsok;
			C_JCC, C_BT: fok = u2.fpred ? taken : !taken && (u2.pred ? (loop_back && ls_ok) : !loop_back);
			C_NONE:  fok = !u2.ser && !u2.stp && (u2.pred ? (loop_back && ls_ok) : (!loop_back || u2.rep));
			default: fok = 1'b0;
		endcase
	end

	// interrupts are accepted at instruction boundaries
	wire int_ok = irq_pending && (irq_level >= sr_r[9:8]) && !int_block && (int_left == 2'd0)
	              && !(rep_busy && !(commit && u2.replast && !u2.rep)) && !(EMU_COMPAT && in_long_int)
	              && (commit ? (u2.cls != C_REP) && !(u2.cls == C_RTI) && !u2.ser : !v2v);
	assign int_take = int_ok && !rst;
	assign irq_ack = int_take;
	assign irq_ack_vector = irq_vector;
	assign push = taken && u2.jsr;
	assign flush = (commit && !fok) || int_take;

	// registered compares
	wire ls_ok = (ls_s == t0h);
	wire x2_rtsok = (x2_eap == t0h);
	always_ff @(posedge clk) x2_at_la <= ((x1_go ? x1_seq : x2_last) == la + 24'd1);

	//==============================================================================================
	// stores and peripheral accesses
	//==============================================================================================
	assign s_x = v2v && u2.stx && !x2_iox && x2_ready;
	assign s_y = v2v && u2.sty && !x2_ioy && x2_ready;
	assign s_p = v2v && u2.stp && x2_ready;
	assign s_xa = x2_eax; assign s_ya = x2_eay; assign s_pa = x2_eap;
	assign s_xd = v1val; assign s_pd = v1val;
	assign s_yd = u2.ysel2 ? v2val : v1val;

	wire x2_xio = (u2.rdx || u2.stx) && x2_iox;
	always_ff @(posedge clk) io_rd <= !rst && commit && (u2.iord || (u2.rdx && x2_iox) || (u2.rdy && x2_ioy));
	always_ff @(posedge clk) io_wr_q <= !rst && commit && (u2.iowr || (u2.stx && x2_iox) || (u2.sty && x2_ioy));
	assign io_wr = io_wr_q;
	always_ff @(posedge clk) io_space <= u2.ioe ? u2.iosp : !x2_xio;
	always_ff @(posedge clk) io_addr  <= u2.ioe ? u2.ioa : x2_xio ? x2_eax[6:0] : x2_eay[6:0];
	always_ff @(posedge clk) io_wdata <= (!u2.ioe && !x2_xio) ? s_yd : v1val;

	assign dbg_retire = commit && !u2.rep;
	assign dbg_retire_pc = u2.pc;
	assign dbg_retire_int = u2.tag;
	assign dbg_retire_ir = u2.ir;
	assign dbg_unimpl = commit && u2.bad;
	assign dbg_x1_io = v1v && x1_io;
	wire [4:0] dbg_cls = u2.cls;
	assign dbg_x1_tag = u1.tag;
	assign dbg_x1_pc = u1.pc;
	assign dbg_x2_exec = v2v && !u2.tag;
	assign dbg_in_long = in_long_int;

	//==============================================================================================
	// commit
	//==============================================================================================
	wire ssh_pop = (u2.v1 == V_RD) && u2.side && (u2.s1 == 6'h3c);

	always_ff @(posedge clk) begin
		if (fpend != 2'd0) sr_r <= sr;
		fpend <= 2'd0;
		rm_dirty <= 1'b0;
		for (int i = 0; i < 8; i++) begin rmode[i] <= m_mode(rm[i]); rmask[i] <= m_mask(rm[i]);
			rmp1[i] <= rm[i] + 24'd1; rmp2[i] <= rm[i] + 24'd2; rmn0[i] <= ~rm[i]; rmn1[i] <= ~rm[i] + 24'd1; end

		// speculative address registers
		if (a_go) begin
			if (ua.upd0) rs[ua.r0] <= a_nr0;
			if (ua.upd1) rs[ua.r1] <= a_nr1;
		end

		if (commit) begin
			npc <= npc_n;
			int_block <= 1'b0;

			// address register updates
			if (u2.upd0) rr[u2.r0] <= x2_nr0;
			if (u2.upd1) rr[u2.r1] <= x2_nr1;

			// write port 1, then write port 2
			if (u2.w1) begin
				case (u2.w1i)
					6'h04: x0 <= v1val;
					6'h05: x1 <= v1val;
					6'h06: y0 <= v1val;
					6'h07: y1 <= v1val;
					6'h08: ra[23:0] <= v1val;
					6'h09: rb[23:0] <= v1val;
					6'h0a: ra[55:48] <= v1val[7:0];
					6'h0b: rb[55:48] <= v1val[7:0];
					6'h0c: ra[47:24] <= v1val;
					6'h0d: rb[47:24] <= v1val;
					6'h0e: ra <= {{8{v1val[23]}}, v1val, 24'd0};
					6'h0f: rb <= {{8{v1val[23]}}, v1val, 24'd0};
					6'h2a: ep <= v1alt;
					6'h30: vba <= v1alt;
					6'h31: sc <= v1alt[4:0];
					6'h38: sz <= v1alt;
					6'h39: sr_r <= v1alt;
					6'h3a: omr <= v1alt;
					6'h3b: sp <= v1alt;
					6'h3c: begin sp <= sp + 24'd1; sc <= sc + 5'd1; ssh[spi + 4'd1] <= v1alt; end
					6'h3d: ssl[ssh_pop ? spi - 4'd1 : spi] <= v1alt;
					6'h3e: la <= v1alt;
					6'h3f: lc <= v1alt;
					default: case (u2.w1i[5:3])
						3'b010: begin rr[u2.w1i[2:0]] <= v1alt; rs[u2.w1i[2:0]] <= v1alt; end
						3'b011: rn[u2.w1i[2:0]] <= v1alt;
						3'b100: begin rm[u2.w1i[2:0]] <= v1alt; rm_dirty <= 1'b1; end
						default: ;
					endcase
				endcase
			end
			if (u2.w2) begin
				case (u2.w2i[3:0])
					4'h4: x0 <= v2val;
					4'h5: x1 <= v2val;
					4'h6: y0 <= v2val;
					4'h7: y1 <= v2val;
					4'h8: ra[23:0] <= v2val;
					4'h9: rb[23:0] <= v2val;
					4'he: ra <= {{8{v2val[23]}}, v2val, 24'd0};
					4'hf: rb <= {{8{v2val[23]}}, v2val, 24'd0};
					default: ;
				endcase
			end
			if (ssh_pop) begin sp <= sp - 24'd1; sc <= sc - 5'd1; end

			// ALU
			if (awe) begin if (u2.d) rb <= res; else ra <= res; end
			if (is_slow ? (u2.sl != SL_CMPU && u2.sl != SL_DIV && u2.sl != SL_MAX && u2.sl != SL_MAXM && !(u2.sl == SL_NORM && !sl_we) && u2.fl != 2'd0)
			            : (u2.fl != 2'd0 && (!u2.ccond || cok))) begin
				fpend <= u2.fl; fres <= res;
				sr_r[SR_V] <= res_v;
				if (res_v && !(is_slow && (u2.sl == SL_SUBL || u2.sl == SL_SUBR))) sr_r[SR_L] <= 1'b1;
			end
			if (u2.setc && (!u2.ccond || cok) && (!u2.acond || u2.ccond)) sr_r[SR_C] <= res_c;
			if (is_slow && u2.sl == SL_DIV) begin sr_r[SR_V] <= sl_v; if (sl_v) sr_r[SR_L] <= 1'b1; end
			if (is_slow && u2.sl == SL_CMPU) begin sr_r[SR_V] <= 1'b0; sr_r[SR_Z] <= sl_z; sr_r[SR_N] <= sl_n; end
			if (is_slow && u2.sl == SL_NORM && sl_nr != 2'd0) begin
				rr[u2.r0] <= (sl_nr == 2'd1) ? rr[u2.r0] + 24'd1 : rr[u2.r0] - 24'd1;
				rs[u2.r0] <= (sl_nr == 2'd1) ? rr[u2.r0] + 24'd1 : rr[u2.r0] - 24'd1;
			end
			if (u2.tccr && cok) begin rr[u2.ir[2:0]] <= rr[u2.ir[10:8]]; rs[u2.ir[2:0]] <= rr[u2.ir[10:8]]; end
			if (u2.btc && !(u2.bop != 2'd0 && u2.w1 && u2.w1i == 6'h39)) sr_r[SR_C] <= bit_v;
			if (lim_hit) sr_r[SR_L] <= 1'b1;

			case (u2.cls)
				C_ANDI: case (u2.ir[1:0])
					2'd0: sr_r[15:8] <= sr_r[15:8] & u2.ir[15:8];
					2'd1: sr_r[7:0] <= sr[7:0] & u2.ir[15:8];
					2'd2: omr[7:0] <= omr[7:0] & u2.ir[15:8];
					default: omr[15:8] <= omr[15:8] & u2.ir[15:8];
				endcase
				C_ORI: case (u2.ir[1:0])
					2'd0: sr_r[15:8] <= sr_r[15:8] | u2.ir[15:8];
					2'd1: sr_r[7:0] <= sr[7:0] | u2.ir[15:8];
					2'd2: omr[7:0] <= omr[7:0] | u2.ir[15:8];
					default: omr[15:8] <= omr[15:8] | u2.ir[15:8];
				endcase
				C_RTS: begin sp <= sp - 24'd1; sc <= sc - 5'd1; end
				C_RTI: begin sp <= sp - 24'd1; sc <= sc - 5'd1; sr_r <= t0l; in_long_int <= 1'b0; int_block <= 1'b1; end
				C_DO, C_DOF: if (!taken) begin
					sp <= sp + 24'd2; sc <= sc + 5'd2;
					ssh[spi + 4'd1] <= la; ssl[spi + 4'd1] <= lc;
					ssh[spi + 4'd2] <= x2_seq; ssl[spi + 4'd2] <= sr;
					la <= x2_eap;
					if (u2.cls == C_DO) lc <= (v1alt == 24'd0) ? 24'd65536 : v1alt;
					sr_r[SR_LF] <= 1'b1; sr_r[SR_FV] <= (u2.cls == C_DOF);
					ls_s <= x2_seq;
				end
				C_WAIT: wait_state <= 1'b1;
				C_REP: rep_busy <= (v1alt != 24'd0);
				default: ;
			endcase
			if (push) begin
				sp <= sp + 24'd1; sc <= sc + 5'd1;
				ssh[spi + 4'd1] <= u2.tag ? npc : x2_seq;
				ssl[spi + 4'd1] <= sr;
				if (u2.tag) begin
					sr_r[SR_S1] <= 1'b0; sr_r[SR_S0] <= 1'b0; sr_r[SR_SA] <= 1'b0; sr_r[SR_LF] <= 1'b0; sr_r[SR_FV] <= 1'b0;
					in_long_int <= 1'b1;
					if (!EMU_COMPAT) sr_r[9:8] <= (int_lvl == 2'd3) ? 2'd3 : int_lvl + 2'd1;
				end
			end
			if (loop_back) begin
				if (!sr_r[SR_FV]) lc <= lc - 24'd1;
				ls_s <= t0h;
			end
			if (loop_exit || u2.cls == C_ENDDO || (u2.cls == C_BRK && taken)) begin
				sr_r[SR_LF] <= t0l[SR_LF];
				sr_r[SR_FV] <= t0l[SR_FV];
				lc <= t1l;
				la <= t1h;
				ls_s <= t2h;
				sp <= sp - 24'd2;
				sc <= sc - 5'd2;
			end
			if (u2.replast && !u2.rep) rep_busy <= 1'b0;
			if (u2.tag) begin
				int_block <= 1'b1;
				int_left <= (u2.len2 || taken) ? 2'd0 : int_left - 2'd1;
			end
		end

		if (int_take) begin
			npc <= npc_n; int_left <= 2'd2; int_lvl <= irq_level; wait_state <= 1'b0;
		end

		// stack copies, compares on registered values
		t0h <= ssh[spi]; t0l <= ssl[spi]; t1h <= ssh[spi - 4'd1]; t1l <= ssl[spi - 4'd1]; t2h <= ssh[spi - 4'd2];
		stk_dirty <= commit && (u2.stk || loop_exit);
		la_dirty  <= commit && loop_exit;

		rs_sync <= flush;
		if (rst) begin
			x0 <= 0; x1 <= 0; y0 <= 0; y1 <= 0; ra <= 0; rb <= 0;
			for (int i = 0; i < 8; i++) begin rr[i] <= 0; rn[i] <= 0; rm[i] <= 24'hffffff; end
			sr_r <= 24'hc00300; omr <= 0; sp <= 0; sz <= 0; la <= 0; lc <= 0; vba <= 0; ep <= 0; sc <= 0; fpend <= 0;
			npc <= reset_pc; wait_state <= 0; in_long_int <= 0; int_block <= 0; int_left <= 0; int_lvl <= 0; rep_busy <= 0;
			ls_s <= 0; rs_sync <= 1'b1;
		end
		// the first instruction after a flush reaches A several cycles later
		if (rs_sync) for (int i = 0; i < 8; i++) rs[i] <= rst ? 24'd0 : rr[i];
	end

	//==============================================================================================
	// pipeline advance
	//==============================================================================================
	always_ff @(posedge clk) begin
		if (d_go) begin ua <= ud; ua_ret <= byp0 ? fp_tgt : iq_t[0]; va <= 1'b1; end
		else if (a_go) va <= 1'b0;

		if (a_go) begin
			um <= derive(ua); vm <= 1'b1; m_early_done <= 1'b0;
			m_eax <= a_eax; m_eay <= a_eay; m_eap <= a_eap; m_seq <= a_seq; m_nr0 <= a_nr0; m_nr1 <= a_nr1;
		end else begin
			if (m_go) vm <= 1'b0;
			if (early) m_early_done <= 1'b1;
		end

		x1_fresh <= m_go;
		if (x1_fresh) begin hx <= x_q; hy <= y_q; hp <= p_q; end
		if (m_go) begin
			u1 <= um; v1v <= 1'b1;
			x1_eax <= m_eax; x1_eay <= m_eay; x1_eap <= m_eap; x1_seq <= m_seq; x1_nr0 <= m_nr0; x1_nr1 <= m_nr1;
			x1_iox <= (&m_eax[23:7]); x1_ioy <= (&m_eay[23:7]);
		end else if (x1_go) v1v <= 1'b0;

		if (x1_go) begin
			u2 <= u1; v2v <= 1'b1;
			x2_eax <= x1_eax; x2_eay <= x1_eay; x2_eap <= x1_eap; x2_seq <= x1_seq; x2_nr0 <= x1_nr0; x2_nr1 <= x1_nr1;
			x2_last <= x1_seq;
			if (MW_MAP) begin
				s_xext <= (x1_eax[23:17] != 7'd0) && !x1_iox; s_yext <= (x1_eay[23:17] != 7'd0) && !x1_ioy; s_pext <= 1'b0;
			end else begin
				s_xext <= (x1_eax[23:17] == 7'd1); s_yext <= (x1_eay[23:17] == 7'd1); s_pext <= (x1_eap[23:17] == 7'd1);
			end
			x2_iox <= x1_iox; x2_ioy <= x1_ioy;
			mxr <= mxd; myr <= myd;
			prod <= mas * mbs;
			case (u1.bs)
				B_X:     opb <= {{8{ob_r[1][23]}}, ob_r[1], ob_r[0]};
				B_Y:     opb <= {{8{ob_r[3][23]}}, ob_r[3], ob_r[2]};
				B_R:     opb <= {{8{brv[23]}}, brv, 24'd0};
				B_IMMZ:  opb <= {8'd0, u1.abs, 24'd0};
				B_IMMS:  opb <= {{8{u1.abs[23]}}, u1.abs, 24'd0};
				B_ONE:   opb <= 56'd1;
				default: opb <= 56'd0;
			endcase
		end else if (commit) v2v <= 1'b0;

		if (early) va <= 1'b0;
		if (flush) begin va <= 1'b0; vm <= 1'b0; v1v <= 1'b0; v2v <= 1'b0; end
		if (rst) begin va <= 1'b0; vm <= 1'b0; v1v <= 1'b0; v2v <= 1'b0; x1_fresh <= 1'b0; end
	end

	initial for (int i = 0; i < 16; i++) begin ssh[i] = 0; ssl[i] = 0; end

endmodule
