// DSP56303 on-chip peripherals as used by the Virus A and the Microwave II firmware:
// interrupt controller, HI08 (host side as FIFOs), ESSI0/ESSI1, triple timer, misc control registers,
// with MW = 1 also DMA (the modes the Microwave uses), host commands and the second ESSI transmitter.
// Behaviour follows gearmulator's peripheral models.

module dsp56303_periph #(
	parameter int HOST_FIFO_AW = 9,       // log2 depth of host FIFOs
	parameter bit MW = 1'b0,              // Microwave II features
	parameter int HRX_W = MW ? 26 : 25        // derived, do not set
)(
	input  logic        clk,
	input  logic        rst,
	input  logic        ce,

	// core peripheral bus (X space only, Y space reads 0)
	input  logic        io_rspace,          // read address (X1 stage of the core), data is combinational
	input  logic [6:0]  io_raddr,
	input  logic        io_rd,              // read side effects / writes at commit
	input  logic        io_wr,
	input  logic        io_space,
	input  logic [6:0]  io_addr,
	input  logic [23:0] io_wdata,
	output logic [23:0] io_rdata,

	// interrupts
	output logic        irq_pending,
	output logic [1:0]  irq_level,
	output logic [7:0]  irq_vector,
	input  logic        irq_ack,
	input  logic [7:0]  irq_ack_vector,

	// timing
	input  logic        slot_tick,          // ESSI slot clock (2 per audio frame)
	output logic        slot_restart,       // MW: the ESSI was switched on or off, the slot clock starts over
	input  logic        timer_tick,         // timer input clock (DSP clock / 2)

	// audio
	output logic [23:0] audio_l,
	output logic [23:0] audio_r,
	output logic        audio_strobe,       // new frame
	input  logic [23:0] audio_in_l,
	input  logic [23:0] audio_in_r,
	output logic [95:0] audio4,             // MW: ESSI0 frame {slot1 TX1, slot1 TX0, slot0 TX1, slot0 TX0}, valid with audio_strobe

	// MW: DMA access to internal X/Y memory (read data one cycle after an accepted read)
	output logic        dma_rd,
	output logic        dma_wr,
	output logic        dma_space,          // 0 = X, 1 = Y
	output logic [23:0] dma_addr,
	output logic [23:0] dma_wdata,
	input  logic        dma_ack,            // the read or write is done in this cycle
	input  logic [23:0] dma_rdata,

	// host side of HI08
	input  logic        host_rx_wr,         // host -> DSP word, bit 24 set: host flag entry (HF1:HF0 in bits 1:0),
	input  logic [HRX_W-1:0] host_rx_data,  // MW: bit 25 set: host command (vector in bits 7:0), taken before the words behind it
	output logic        host_rx_full,
	output logic [HOST_FIFO_AW:0] host_rx_count,
	input  logic        host_tx_rd,         // DSP -> host word
	output logic [23:0] host_tx_data,
	output logic        host_tx_empty,
	output logic [1:0]  host_flags_out,     // HF2, HF3 (DSP -> host)
	output logic [23:0] dbg_iprp,
	output logic [23:0] dbg_iprc,
	input  logic        dbg_dsr0_ovr,       // MW test bench: reads of DSR0 return dbg_dsr0_val
	input  logic [23:0] dbg_dsr0_val
);

	// register writes come from the core or, in a cycle without one, from the DMA
	logic        dmaw_req;                  // DMA wants to write a peripheral register
	logic [6:0]  dmaw_a;
	logic [23:0] dmaw_d;
	wire core_wr = ce && io_wr && !io_space;
	wire rd = ce && io_rd && !io_space;
	wire wr = core_wr || (MW && dmaw_req);
	wire dmaw_go = MW && dmaw_req && !core_wr;
	wire [23:0] wa = {17'h1ffff, core_wr ? io_addr : dmaw_a};
	wire [23:0] wdat = core_wr ? io_wdata : dmaw_d;
	wire [23:0] ra = {17'h1ffff, io_raddr};

	//==============================================================================================
	// misc registers
	//==============================================================================================
	logic [23:0] iprc, iprp, pctl, bcr, dcr, aar0, aar1, aar2, aar3, ogdb;
	logic [5:0]  pcrc, prrc, pdrc, pcrd, prrd, pdrd;
	assign dbg_iprp = iprp;
	assign dbg_iprc = iprc;
	wire [23:0] rda = {17'h1ffff, io_addr};   // address of the core's read side effects
	// MW host command (HI08 section)
	logic       hc_q, hc_req, hc_pop;
	logic [7:0] hc_vec;

	//==============================================================================================
	// interrupt sources: edge requests -> pending latches
	//==============================================================================================
	// vector index = vector >> 1 (0..63)
	logic [63:0] pend;
	logic [63:0] req;          // one cycle requests from sources

	// level code (0 = disabled, 1..3 = IPL 0..2) per vector
	function automatic logic [1:0] lvl_code(input logic [5:0] vi);
		logic [7:0] v;
		v = {vi, 1'b0};
		if (v >= 8'h24 && v <= 8'h2e)      lvl_code = iprp[9:8];   // timers
		else if (v >= 8'h30 && v <= 8'h3a) lvl_code = iprp[3:2];   // ESSI0
		else if (v >= 8'h40 && v <= 8'h4a) lvl_code = iprp[5:4];   // ESSI1
		else if (v >= 8'h50 && v <= 8'h5a) lvl_code = iprp[7:6];   // SCI
		else if (v >= 8'h60 && v <= 8'hfe) lvl_code = iprp[1:0];   // HI08 (+ host commands)
		else lvl_code = 2'd0;
	endfunction

	// Order of the sources within one priority level (56303): host, ESSI0, ESSI1, timers. Within an ESSI the
	// "last slot" interrupt comes before "transmit data": the firmware resets its output pointer there, serving
	// them the other way round swaps the left and right channel.
	localparam int NSRC = 21;
	function automatic logic [5:0] src(input int k);
		case (k)
			0: src = 6'h32;  1: src = 6'h31;  2: src = 6'h30;                                      // $64 command, $62 TX, $60 RX
			3: src = 6'h19;  4: src = 6'h18;  5: src = 6'h1a;  6: src = 6'h1c;  7: src = 6'h1d;  8: src = 6'h1b;   // ESSI0
			9: src = 6'h21; 10: src = 6'h20; 11: src = 6'h22; 12: src = 6'h24; 13: src = 6'h25; 14: src = 6'h23;   // ESSI1
			15: src = 6'h13; 16: src = 6'h12; 17: src = 6'h15; 18: src = 6'h14; 19: src = 6'h17; default: src = 6'h16; // timers
		endcase
	endfunction
	// Two registered stages; a request that was just
	// acknowledged may still be visible for two cycles, the core does not take interrupts that soon again.
	logic [2:0][NSRC-1:0] act, act_c;
	logic       ip_c;
	logic [1:0] il_c;
	logic [7:0] iv_c;
	always_comb begin
		for (int l = 0; l < 3; l++) for (int k = 0; k < NSRC; k++)
			act_c[l][k] = pend[src(k)] && (lvl_code(src(k)) == 2'(l + 1)) && !(irq_ack && irq_ack_vector[7:1] == {1'b0, src(k)});
		ip_c = 1'b0; il_c = 2'd0; iv_c = 8'd0;
		for (int l = 0; l < 3; l++) for (int k = NSRC - 1; k >= 0; k--) if (act[l][k]) begin
			ip_c = 1'b1; il_c = 2'(l); iv_c = {1'b0, src(k), 1'b0};
		end
		// a host command comes first within the level of the HI08
		if (MW && hc_q && hc_req && !hc_pop && (!ip_c || iprp[1:0] - 2'd1 >= il_c)) begin
			ip_c = 1'b1; il_c = iprp[1:0] - 2'd1; iv_c = hc_vec;
		end
	end
	always_ff @(posedge clk) hc_q <= !rst && hc_req && !hc_pop;
	always_ff @(posedge clk) begin
		act <= rst ? '0 : act_c;
		irq_pending <= ip_c && !rst && !irq_ack;
		irq_level <= il_c; irq_vector <= iv_c;
	end

	always_ff @(posedge clk) begin
		if (rst) begin
			pend <= 64'd0;
		end else begin
			for (int i = 0; i < 64; i++) begin
				if (req[i]) pend[i] <= 1'b1;
				if (lvl_code(i[5:0]) == 2'd0) pend[i] <= 1'b0;
			end
			if (irq_ack) pend[irq_ack_vector[7:1]] <= 1'b0;
		end
	end

	//==============================================================================================
	// HI08
	//==============================================================================================
	logic [23:0] hcr, hpcr, hddr, hdr, hbar;
	logic        hi_rx_wait;        // rx interrupt raised, waiting for a read
	logic        htde_q;

	// host -> DSP FIFO
	localparam int FD = 1 << HOST_FIFO_AW;
	logic [HRX_W-1:0] rxf [FD];
	logic [1:0]  hf01;
	logic [HOST_FIFO_AW-1:0] rxf_wp, rxf_rp;
	logic [HOST_FIFO_AW:0]   rxf_cnt;
	// DSP -> host FIFO
	logic [23:0] txf [FD];
	logic [HOST_FIFO_AW-1:0] txf_wp, txf_rp;
	logic [HOST_FIFO_AW:0]   txf_cnt;

	wire rx_head_cmd  = MW && (rxf_cnt != 0) && rxf[rxf_rp][HRX_W-1];
	wire rx_head_flag = (rxf_cnt != 0) && rxf[rxf_rp][24] && !rx_head_cmd;
	wire rx_empty = (rxf_cnt == 0) || rx_head_flag || rx_head_cmd;
	// host command at the head of the FIFO: an interrupt with its vector while HCIE is set, removed when the core takes it
	assign hc_vec = rxf[rxf_rp][7:0];
	assign hc_req = rx_head_cmd && hcr[2] && (iprp[1:0] != 2'd0);
	assign hc_pop = MW && hc_q && irq_ack && irq_ack_vector == hc_vec && rx_head_cmd;
	wire tx_full  = (txf_cnt == FD);
	logic        htx_full;          // HTX register holds a word not yet moved into the FIFO
	logic [23:0] htx_reg;
	wire htde     = !htx_full;
	wire [23:0] hsr = {19'd0, hf01[1], hf01[0], 1'b0, htde, !rx_empty};	// HCP stays 0 as in gearmulator

	assign host_rx_full  = (rxf_cnt == FD);
	assign host_rx_count = rxf_cnt;
	// MW: no FIFO towards the host, a word that is not taken yet is replaced by the next one (gearmulator's HOTX)
	assign host_tx_empty = MW ? !htx_full : (txf_cnt == 0);
	assign host_tx_data  = MW ? htx_reg : txf[txf_rp];
	assign host_flags_out = hcr[4:3];

	wire hrx_pop  = (rd && io_addr == 7'h46 && !rx_empty) || rx_head_flag || hc_pop;
	wire htx_wr   = core_wr && io_addr == 7'h47;
	wire htx_push = MW ? (host_tx_rd && htx_full) : (htx_full && !tx_full);
	wire host_push = host_rx_wr && rxf_cnt != FD;
	wire host_pop  = host_tx_rd && txf_cnt != 0;

	always_ff @(posedge clk) begin
		if (host_push) begin rxf[rxf_wp] <= host_rx_data; end
		if (htx_push)  begin txf[txf_wp] <= htx_reg; end
		if (htx_wr)    begin htx_reg <= io_wdata; end
	end

	always_ff @(posedge clk) begin
		if (rst) begin
			rxf_wp <= 0; rxf_rp <= 0; rxf_cnt <= 0; hf01 <= 2'd0;
			txf_wp <= 0; txf_rp <= 0; txf_cnt <= 0; htx_full <= 1'b0;
		end else begin
			// host side is not gated by ce
			if (host_push) rxf_wp <= rxf_wp + 1'd1;
			if (host_pop)  txf_rp <= txf_rp + 1'd1;
			if (hrx_pop)   rxf_rp <= rxf_rp + 1'd1;
			if (rx_head_flag) hf01 <= rxf[rxf_rp][1:0];
			if (htx_push)  txf_wp <= txf_wp + 1'd1;
			if (htx_wr) htx_full <= 1'b1;
			else if (htx_push) htx_full <= 1'b0;
			rxf_cnt <= rxf_cnt + (host_push ? 1'd1 : 1'd0) - (hrx_pop ? 1'd1 : 1'd0);
			txf_cnt <= txf_cnt + (htx_push ? 1'd1 : 1'd0) - (host_pop ? 1'd1 : 1'd0);
		end
	end

	//==============================================================================================
	// ESSI
	//==============================================================================================
	typedef struct packed {
		logic [23:0] cra, crb, sr, tsr, tsma, tsmb, rsma, rsmb, rx;
		logic [23:0] tx0, tx1, tx2;
		logic [2:0]  written;
		logic        rx_full;           // m_readRX
		logic [4:0]  txslot, rxslot;
	} essi_t;

	essi_t es [2];
	logic [23:0] frame_l, frame_r;
	logic [1:0]  te_kick;                // MW: transmitters switched on or off by a CRB write: one transmit slot right away (gearmulator)
	logic [47:0] frame_s0;               // MW: slot 0 of the frame {TX1, TX0}
	logic [31:0] dtrig;                  // MW: DMA request sources raised in this cycle (index = DRS)
	logic [1:0]  dma_rxclr;              // MW: the DMA read the receive register of ESSI0/1

	// SSISR bits
	localparam TFS = 2, RFS = 3, TUE = 4, ROE = 5, TDE = 6, RDF = 7;
	// CRB bits
	localparam TE2 = 14, TE1 = 15, TE0 = 16, RE = 17, TIE = 18, RIE = 19, TLIE = 20, RLIE = 21, TEIE = 22, REIE = 23;

	//==============================================================================================
	// timers
	//==============================================================================================
	logic [23:0] tcsr [3], tlr [3], tcpr [3], tcr [3];
	logic [23:0] tplr, tpcr;
	// TCSR bits
	localparam T_TE = 0, T_TOIE = 1, T_TCIE = 2, T_INV = 8, T_TRM = 9, T_DIR = 11, T_DI = 12, T_DO = 13, T_PCE = 15, T_TOF = 20, T_TCF = 21;


	//==============================================================================================
	// DMA (MW): six channels; transfers are done for the modes the Microwave II uses:
	// three-dimensional addressing on one side with no update on the other (DAM = 1x0xxx, counter
	// mode 0), triggered by a request, word by word. As gearmulator: the registers DSR/DDR/DCO
	// read back as written and moved, a channel is armed when DE is set and DSR and DDR were written,
	// a request raised before the channel was armed is not served.
	//==============================================================================================
	logic [23:0] dsr [6], ddr [6], dco [6], dmcr [6], dor [4];
	logic [11:0] cnt_h [6], cnt_hi [6];
	logic [5:0]  cnt_m [6], cnt_mi [6], cnt_l [6], cnt_li [6];
	logic [5:0]  dsrw, ddrw, armed, dpend;
	logic [2:0]  dch;                    // channel being served
	logic [1:0]  dst;                    // 0 idle, 1 read issued, 2 data, 3 write
	logic [23:0] dval;
	logic        dbg_dma_bad;            // a transfer in a mode that is not implemented
	// register index from the address: $ffffd8 + 4 * (5 - channel) + {DCR, DCO, DDR, DSR}
	function automatic logic [2:0] dma_ch(input logic [6:0] a); dma_ch = 3'(5 - ((a - 7'h58) >> 2)); endfunction
	// register writes of the core reach the DMA one clock later (timing)
	logic        dw_q; logic [6:0] da_q; logic [23:0] dd_q;
	always_ff @(posedge clk) begin dw_q <= MW && core_wr && !rst; da_q <= io_addr; dd_q <= io_wdata; end
	wire dma_reg_w = dw_q && da_q >= 7'h58 && da_q <= 7'h6f;
	wire [2:0] wch = dma_ch(da_q);
	wire [1:0] wfn = da_q[1:0];          // 0 DCR, 1 DCO, 2 DDR, 3 DSR
	function automatic logic [5:0] dam_of(input logic [23:0] c); dam_of = c[9:4]; endfunction
	function automatic logic is_periph(input logic [1:0] sp, input logic [23:0] a); is_periph = (sp != 2'd2) && (&a[23:7]); endfunction

	// initial counters of a channel from DCO (three-dimensional, counter mode 0: H = DCO[23:12], M = [11:6], L = [5:0])
	task automatic arm(input int c, input logic [23:0] cr, input logic [23:0] co);
		armed[c] <= 1'b1;
		cnt_hi[c] <= co[23:12]; cnt_mi[c] <= co[11:6]; cnt_li[c] <= co[5:0];
		cnt_h[c] <= co[23:12];  cnt_m[c] <= co[11:6];  cnt_l[c] <= co[5:0];
	endtask

	logic [5:0] dreq_c;
	always_comb for (int c = 0; c < 6; c++) dreq_c[c] = armed[c] && dmcr[c][23] && dtrig[dmcr[c][15:11]] && (dmcr[c][21:19] != 3'd3);

	always_ff @(posedge clk) begin
		dma_rd <= 1'b0; dma_wr <= 1'b0; dma_rxclr <= 2'd0;
		if (rst || !MW) begin
			for (int c = 0; c < 6; c++) begin dsr[c] <= 0; ddr[c] <= 0; dco[c] <= 0; dmcr[c] <= 0; cnt_h[c] <= 0; cnt_m[c] <= 0; cnt_l[c] <= 0;
				cnt_hi[c] <= 0; cnt_mi[c] <= 0; cnt_li[c] <= 0; end
			for (int i = 0; i < 4; i++) dor[i] <= 0;
			dsrw <= 0; ddrw <= 0; armed <= 0; dpend <= 0; dst <= 2'd0; dch <= 3'd0; dmaw_req <= 1'b0; dbg_dma_bad <= 1'b0;
			dma_space <= 1'b0; dma_addr <= 24'd0; dma_wdata <= 24'd0; dval <= 24'd0; dmaw_a <= 7'd0; dmaw_d <= 24'd0;
		end else begin
			logic [5:0] pend_n;
			pend_n = dpend | dreq_c;
			// register writes by the core
			if (dma_reg_w) begin
				case (wfn)
					2'd0: if (dmcr[wch] != dd_q) begin
						dmcr[wch] <= dd_q; armed[wch] <= 1'b0; pend_n[wch] = 1'b0;
						if (dd_q[23] && dsrw[wch] && ddrw[wch]) arm(wch, dd_q, dco[wch]);
					end
					2'd1: if (dco[wch] != dd_q) begin
						dco[wch] <= dd_q;
						if (!armed[wch] && dmcr[wch][23] && dsrw[wch] && ddrw[wch]) arm(wch, dmcr[wch], dd_q);
					end
					2'd2: begin ddr[wch] <= dd_q; ddrw[wch] <= 1'b1; if (!ddrw[wch] && !armed[wch] && dmcr[wch][23] && dsrw[wch]) arm(wch, dmcr[wch], dco[wch]); end
					2'd3: begin dsr[wch] <= dd_q; dsrw[wch] <= 1'b1; if (!dsrw[wch] && !armed[wch] && dmcr[wch][23] && ddrw[wch]) arm(wch, dmcr[wch], dco[wch]); end
				endcase
			end
			if (dw_q && da_q >= 7'h70 && da_q <= 7'h73) dor[3 - (da_q - 7'h70)] <= dd_q;

			// one word transfer at a time, lowest channel first
			case (dst)
				2'd0: begin
					if (pend_n != 6'd0) begin
						logic [2:0] c;
						c = 3'd0;
						for (int i = 5; i >= 0; i--) if (pend_n[i]) c = 3'(i);
						pend_n[c] = 1'b0;
						dch <= c;
						if (!dmcr[c][10] || dmcr[c][9:7] != 3'b100 || dmcr[c][5:4] != 2'd0) dbg_dma_bad <= 1'b1;
						// source
						if (is_periph(dmcr[c][1:0], dsr[c])) begin
							dval <= (dsr[c][6:0] == 7'h38) ? (es[0].crb[RE] ? es[0].rx : 24'd0) : (dsr[c][6:0] == 7'h28) ? (es[1].crb[RE] ? es[1].rx : 24'd0) : 24'd0;
							if (dsr[c][6:0] == 7'h38) dma_rxclr[0] <= 1'b1;
							if (dsr[c][6:0] == 7'h28) dma_rxclr[1] <= 1'b1;
							dst <= 2'd3;
						end else begin
							dma_rd <= 1'b1; dma_space <= dmcr[c][0]; dma_addr <= dsr[c];
							dst <= 2'd1;
						end
					end
				end
				2'd1: if (dma_ack) dst <= 2'd2; else dma_rd <= 1'b1;
				2'd2: begin dval <= dma_rdata; dst <= 2'd3; end
				2'd3: begin
					logic done;
					done = 1'b0;
					if (is_periph(dmcr[dch][3:2], ddr[dch])) begin
						if (!dmaw_req) begin dmaw_req <= 1'b1; dmaw_a <= ddr[dch][6:0]; dmaw_d <= dval; end
						else if (dmaw_go) begin dmaw_req <= 1'b0; done = 1'b1; end
					end else begin
						if (!dma_wr || !dma_ack) begin dma_wr <= 1'b1; dma_space <= dmcr[dch][2]; dma_addr <= ddr[dch]; dma_wdata <= dval; end
						if (dma_wr && dma_ack) begin dma_wr <= 1'b0; done = 1'b1; end
					end
					if (done) begin
						// address update of the three-dimensional side
						logic sel;
						logic [23:0] a, offa, offb;
						sel = dmcr[dch][6];
						a = sel ? ddr[dch] : dsr[dch];
						offa = dor[{sel, 1'b0}]; offb = dor[{sel, 1'b1}];
						if (cnt_l[dch] == 6'd0) begin
							cnt_l[dch] <= cnt_li[dch];
							if (cnt_m[dch] == 6'd0) begin
								cnt_m[dch] <= cnt_mi[dch];
								if (cnt_h[dch] == 12'd0) begin
									cnt_h[dch] <= cnt_hi[dch];
									if (dmcr[dch][21:19] <= 3'd3) dmcr[dch][23] <= 1'b0;   // block done: modes 0-3 clear DE
								end else cnt_h[dch] <= cnt_h[dch] - 12'd1;
								a = a + offb;
							end else begin
								cnt_m[dch] <= cnt_m[dch] - 6'd1;
								a = a + offa;
							end
						end else begin
							a = a + 24'd1;
							cnt_l[dch] <= cnt_l[dch] - 6'd1;
						end
						if (sel) ddr[dch] <= a; else dsr[dch] <= a;
						dst <= 2'd0;
					end
				end
			endcase
			dpend <= pend_n;
		end
	end

	//==============================================================================================
	// register read
	//==============================================================================================
	always_comb begin
		io_rdata = 24'd0;
		if (!io_rspace) begin
			case (ra)
				24'hffffff: io_rdata = iprc;
				24'hfffffe: io_rdata = iprp;
				24'hfffffd: io_rdata = pctl;
				24'hfffffc: io_rdata = ogdb;
				24'hfffffb: io_rdata = bcr;
				24'hfffffa: io_rdata = dcr;
				24'hfffff9: io_rdata = aar0;
				24'hfffff8: io_rdata = aar1;
				24'hfffff7: io_rdata = aar2;
				24'hfffff6: io_rdata = aar3;
				24'hfffff5: io_rdata = 24'h005303;
				// HI08
				24'hffffc2: io_rdata = hcr;
				24'hffffc3: io_rdata = hsr;
				24'hffffc4: io_rdata = hpcr;
				24'hffffc5: io_rdata = hbar;
				24'hffffc6: io_rdata = rx_empty ? 24'd0 : rxf[rxf_rp][23:0];
				24'hffffc8: io_rdata = hddr;
				24'hffffc9: io_rdata = hdr;
				// ESSI0
				24'hffffbf: io_rdata = {18'd0, pcrc};
				24'hffffbe: io_rdata = {18'd0, prrc};
				24'hffffbd: io_rdata = {18'd0, pdrc};
				24'hffffbc: io_rdata = es[0].tx0;
				24'hffffbb: io_rdata = es[0].tx1;
				24'hffffba: io_rdata = es[0].tx2;
				24'hffffb9: io_rdata = es[0].tsr;
				24'hffffb8: io_rdata = es[0].crb[RE] ? es[0].rx : 24'd0;
				24'hffffb7: io_rdata = es[0].sr;
				24'hffffb6: io_rdata = es[0].crb;
				24'hffffb5: io_rdata = es[0].cra;
				24'hffffb4: io_rdata = es[0].tsma;
				24'hffffb3: io_rdata = es[0].tsmb;
				24'hffffb2: io_rdata = es[0].rsma;
				24'hffffb1: io_rdata = es[0].rsmb;
				// ESSI1
				24'hffffaf: io_rdata = {18'd0, pcrd};
				24'hffffae: io_rdata = {18'd0, prrd};
				24'hffffad: io_rdata = {18'd0, pdrd};
				24'hffffac: io_rdata = es[1].tx0;
				24'hffffab: io_rdata = es[1].tx1;
				24'hffffaa: io_rdata = es[1].tx2;
				24'hffffa9: io_rdata = es[1].tsr;
				24'hffffa8: io_rdata = es[1].crb[RE] ? es[1].rx : 24'd0;
				24'hffffa7: io_rdata = es[1].sr;
				24'hffffa6: io_rdata = es[1].crb;
				24'hffffa5: io_rdata = es[1].cra;
				24'hffffa4: io_rdata = es[1].tsma;
				24'hffffa3: io_rdata = es[1].tsmb;
				24'hffffa2: io_rdata = es[1].rsma;
				24'hffffa1: io_rdata = es[1].rsmb;
				// timers
				24'hffff8f: io_rdata = tcsr[0];
				24'hffff8e: io_rdata = tlr[0];
				24'hffff8d: io_rdata = tcpr[0];
				24'hffff8c: io_rdata = tcr[0];
				24'hffff8b: io_rdata = tcsr[1];
				24'hffff8a: io_rdata = tlr[1];
				24'hffff89: io_rdata = tcpr[1];
				24'hffff88: io_rdata = tcr[1];
				24'hffff87: io_rdata = tcsr[2];
				24'hffff86: io_rdata = tlr[2];
				24'hffff85: io_rdata = tcpr[2];
				24'hffff84: io_rdata = tcr[2];
				24'hffff83: io_rdata = tplr;
				24'hffff82: io_rdata = tpcr;
				default: io_rdata = 24'd0;
			endcase
			if (MW && io_raddr >= 7'h58 && io_raddr <= 7'h6f) begin
				logic [2:0] c;
				c = dma_ch(io_raddr);
				case (io_raddr[1:0])
					2'd0: io_rdata = dmcr[c];
					2'd1: io_rdata = dco[c];
					2'd2: io_rdata = ddr[c];
					2'd3: io_rdata = dsr[c];
				endcase
			end
			if (MW && io_raddr >= 7'h70 && io_raddr <= 7'h73) io_rdata = dor[3 - (io_raddr - 7'h70)];
			if (MW && dbg_dsr0_ovr && io_raddr == 7'h6f) io_rdata = dbg_dsr0_val;
		end
	end

	//==============================================================================================
	// sequential: registers, ESSI, timers, interrupt requests
	//==============================================================================================
	always_ff @(posedge clk) begin
		req <= 64'd0;
		audio_strobe <= 1'b0;
		slot_restart <= 1'b0;
		dtrig <= 32'd0;
		if (rst) begin
			iprc <= 0; iprp <= 0; pctl <= 0; bcr <= 0; dcr <= 0; aar0 <= 0; aar1 <= 0; aar2 <= 0; aar3 <= 0; ogdb <= 0;
			pcrc <= 0; prrc <= 0; pdrc <= 0; pcrd <= 0; prrd <= 0; pdrd <= 0;
			hcr <= 0; hpcr <= 0; hddr <= 0; hdr <= 0; hbar <= 0;
			hi_rx_wait <= 1'b0; htde_q <= 1'b0;
			for (int i = 0; i < 2; i++) es[i] <= '0;
			for (int i = 0; i < 3; i++) begin tcsr[i] <= 0; tlr[i] <= 0; tcpr[i] <= 0; tcr[i] <= 0; end
			tplr <= 0; tpcr <= 0;
			frame_l <= 0; frame_r <= 0;
			te_kick <= 2'd0; frame_s0 <= 48'd0; audio4 <= 96'd0;
			audio_l <= 0; audio_r <= 0;
		end else if (ce) begin
			logic [63:0] rq;
			rq = 64'd0;

			//--------------------------------------------------------------------------------------
			// writes
			//--------------------------------------------------------------------------------------
			if (wr) begin
				case (wa)
					24'hffffff: iprc <= wdat;
					24'hfffffe: iprp <= wdat;
					24'hfffffd: pctl <= wdat;
					24'hfffffc: ogdb <= wdat;
					24'hfffffb: bcr <= wdat;
					24'hfffffa: dcr <= wdat;
					24'hfffff9: aar0 <= wdat;
					24'hfffff8: aar1 <= wdat;
					24'hfffff7: aar2 <= wdat;
					24'hfffff6: aar3 <= wdat;
					24'hffffc2: hcr <= wdat;
					24'hffffc4: hpcr <= wdat;
					24'hffffc5: hbar <= wdat;
					24'hffffc8: hddr <= wdat;
					24'hffffc9: hdr <= wdat;
					24'hffffbf: pcrc <= wdat[5:0];
					24'hffffbe: prrc <= wdat[5:0];
					24'hffffbd: pdrc <= wdat[5:0];
					24'hffffaf: pcrd <= wdat[5:0];
					24'hffffae: prrd <= wdat[5:0];
					24'hffffad: pdrd <= wdat[5:0];
					24'hffff83: tplr <= wdat;
					default: ;
				endcase
				// ESSI registers
				for (int e = 0; e < 2; e++) begin
					logic [23:0] base;
					base = e ? 24'hffffa0 : 24'hffffb0;
					if (wa == base + 24'hc || wa == base + 24'hb || wa == base + 24'ha) begin
						logic [1:0] ti;
						logic [2:0] wn;
						ti = (wa == base + 24'hc) ? 2'd0 : (wa == base + 24'hb) ? 2'd1 : 2'd2;
						if (ti == 2'd0) es[e].tx0 <= wdat;
						if (ti == 2'd1) es[e].tx1 <= wdat;
						if (ti == 2'd2) es[e].tx2 <= wdat;
						// written bits mirror TE bits: TE0 = bit 2, TE1 = bit 1, TE2 = bit 0
						wn = es[e].written | (3'b100 >> ti);
						es[e].written <= wn;
						if (wn == es[e].crb[TE0:TE2]) begin
							es[e].sr[TUE] <= 1'b0;
							es[e].sr[TDE] <= 1'b0;
						end
					end
					if (wa == base + 24'h9) es[e].tsr <= wdat;
					if (wa == base + 24'h8) es[e].rx <= wdat;
					if (wa == base + 24'h7) es[e].sr <= wdat;
					if (wa == base + 24'h6) begin
						es[e].crb <= wdat;
						if (MW && (wdat[TE0:TE2] != es[e].crb[TE0:TE2] || wdat[RE] != es[e].crb[RE])) slot_restart <= 1'b1;
						if (MW && wdat[TE0:TE2] != es[e].crb[TE0:TE2]) te_kick[e] <= 1'b1;
					end
					if (wa == base + 24'h5) es[e].cra <= wdat;
					if (wa == base + 24'h4) es[e].tsma <= wdat;
					if (wa == base + 24'h3) es[e].tsmb <= wdat;
					if (wa == base + 24'h2) es[e].rsma <= wdat;
					if (wa == base + 24'h1) es[e].rsmb <= wdat;
				end
				// timers
				for (int t = 0; t < 3; t++) begin
					logic [23:0] base;
					base = 24'hffff8f - 24'(t * 4);
					if (wa == base) begin
						logic [23:0] v;
						logic [3:0] m;
						v = wdat;
						m = wdat[7:4];
						if (!tcsr[t][T_TE] && v[T_TE]) begin
							if (m <= 4'd3 || m == 4'd9 || m == 4'd10) tcr[t] <= tlr[t];
						end else if (tcsr[t][T_TE] && !v[T_TE]) begin
							v[T_TOF] = 1'b1; v[T_TCF] = 1'b1;
						end
						// flags reset by writing 1
						begin
							logic tof, tcf;
							tof = tcsr[t][T_TOF] && !v[T_TOF];
							tcf = tcsr[t][T_TCF] && !v[T_TCF];
							v[T_TOF] = tof; v[T_TCF] = tcf;
						end
						v[T_DI] = tcsr[t][T_DI];
						tcsr[t] <= v;
					end
					if (wa == base - 24'd1) tlr[t] <= wdat;
					if (wa == base - 24'd2) tcpr[t] <= wdat;
					if (wa == base - 24'd3) tcr[t] <= wdat;
				end
			end

			// ESSI RX read clears RDF/ROE
			for (int e = 0; e < 2; e++) begin
				if (MW && dma_rxclr[e] && es[e].crb[RE]) begin
					es[e].rx_full <= 1'b0;
					es[e].sr[RDF] <= 1'b0;
					es[e].sr[ROE] <= 1'b0;
				end
				if (rd && rda == (e ? 24'hffffa8 : 24'hffffb8) && es[e].crb[RE]) begin
					es[e].rx_full <= 1'b0;
					es[e].sr[RDF] <= 1'b0;
					es[e].sr[ROE] <= 1'b0;
				end
			end

			//--------------------------------------------------------------------------------------
			// ESSI slot processing
			//--------------------------------------------------------------------------------------
			if (slot_tick || (MW && te_kick != 2'd0)) begin
				logic [31:0] dt;
				dt = 32'd0;
				for (int e = 0; e < 2; e++) begin
					logic [2:0] tem;
					logic [4:0] dc;
					logic [4:0] ns;
					logic tue;
					tem = es[e].crb[TE0:TE2];
					dc = es[e].cra[16:12];
					if (MW) te_kick[e] <= 1'b0;
					// TX
					if (tem != 3'd0 && (slot_tick || (MW && te_kick[e]))) begin
						if (MW) begin
							dt[e ? 13 : 11] = 1'b1;     // ESSI transmit data request for the DMA
							if (e == 0) begin
								if (es[e].txslot == 5'd0) frame_s0 <= {es[e].tx1, es[e].tx0};
							end
						end
						tue = es[e].sr[TUE];
						if ((es[e].written & tem) != tem) tue = 1'b1;
						if (e == 0) begin
							if (es[e].txslot == 5'd0) frame_l <= es[e].tx0;
							if (es[e].txslot == 5'd1) frame_r <= es[e].tx0;
						end
						es[e].sr[TDE] <= 1'b1;
						es[e].written <= 3'd0;
						es[e].sr[TFS] <= (es[e].txslot == 5'd0);
						ns = es[e].txslot + 5'd1;
						if (ns > dc) begin
							ns = 5'd0;
							if (e == 0) begin
								audio_l <= frame_l;
								audio_r <= (es[e].txslot == 5'd1) ? es[e].tx0 : frame_r;
								audio_strobe <= 1'b1;
								if (MW) audio4 <= {es[e].tx1, es[e].tx0, (es[e].txslot == 5'd0) ? {es[e].tx1, es[e].tx0} : frame_s0};
							end
							if (es[e].crb[TLIE]) rq[(e ? 8'h4a : 8'h3a) >> 1] = 1'b1;
						end
						es[e].txslot <= ns;
						if (tue && es[e].crb[TEIE]) begin
							rq[(e ? 8'h48 : 8'h38) >> 1] = 1'b1;
							tue = 1'b0;
						end else if (es[e].crb[TIE]) begin
							rq[(e ? 8'h46 : 8'h36) >> 1] = 1'b1;
						end
						es[e].sr[TUE] <= tue;
					end
					// RX
					if (es[e].crb[RE] && slot_tick) begin
						logic roe;
						if (MW) dt[e ? 12 : 10] = 1'b1;     // ESSI receive data request for the DMA
						roe = es[e].sr[ROE] | es[e].rx_full;
						es[e].rx <= (e == 0) ? ((es[e].rxslot == 5'd0) ? audio_in_l : audio_in_r) : 24'd0;
						es[e].rx_full <= 1'b1;
						es[e].sr[RDF] <= 1'b1;
						es[e].sr[RFS] <= (es[e].rxslot == 5'd0);
						if (roe && es[e].crb[REIE]) begin
							rq[(e ? 8'h42 : 8'h32) >> 1] = 1'b1;
							roe = 1'b0;
						end else if (es[e].crb[RIE]) begin
							rq[(e ? 8'h40 : 8'h30) >> 1] = 1'b1;
						end
						es[e].sr[ROE] <= roe;
						ns = es[e].rxslot + 5'd1;
						if (ns > dc) begin
							ns = 5'd0;
							if (es[e].crb[RLIE]) rq[(e ? 8'h44 : 8'h34) >> 1] = 1'b1;
						end
						es[e].rxslot <= ns;
					end
				end
				dtrig <= dt;
			end

			//--------------------------------------------------------------------------------------
			// timers
			//--------------------------------------------------------------------------------------
			if (timer_tick) begin
				for (int t = 0; t < 3; t++) begin
					if (tcsr[t][T_TE] && !tcsr[t][T_PCE]) begin
						logic [3:0] m;
						logic pwm, ovf, cmp;
						logic [23:0] nx;
						m = tcsr[t][7:4];
						pwm = (m == 4'd7);
						ovf = 1'b0; cmp = 1'b0;
						if (tcsr[t][T_TRM] && !(m == 4'd4 || m == 4'd5 || m == 4'd6)) begin
							if (pwm) begin
								// TLR .. FFFFFF, 0, TLR ...
								if (tcr[t] == 24'hffffff) begin nx = 24'd0; ovf = 1'b1; end
								else if (tcr[t] == 24'd0 && tlr[t] != 24'd0) nx = tlr[t];
								else nx = tcr[t] + 24'd1;
							end else begin
								if (tcr[t] == tcpr[t]) nx = tlr[t];
								else nx = tcr[t] + 24'd1;
								if (tcr[t] == 24'hffffff && tcr[t] != tcpr[t]) ovf = 1'b1;
							end
						end else begin
							nx = tcr[t] + 24'd1;
							ovf = (tcr[t] == 24'hffffff);
						end
						cmp = (tcpr[t] != 24'd0) && (nx == tcpr[t]) && !(m == 4'd4 || m == 4'd5 || m == 4'd6);
						tcr[t] <= nx;
						if (ovf) begin
							if (tcsr[t][T_TOIE]) rq[(8'h26 + 8'(t * 4)) >> 1] = 1'b1;
							else tcsr[t][T_TOF] <= 1'b1;
						end
						if (cmp) begin
							if (tcsr[t][T_TCIE]) rq[(8'h24 + 8'(t * 4)) >> 1] = 1'b1;
							tcsr[t][T_TCF] <= 1'b1;
						end
					end
				end
			end

			//--------------------------------------------------------------------------------------
			// HI08 interrupt requests
			//--------------------------------------------------------------------------------------
			if (hrx_pop) hi_rx_wait <= 1'b0;
			if (!hi_rx_wait && !rx_empty && hcr[0] && !hrx_pop) begin
				rq[8'h60 >> 1] = 1'b1;
				hi_rx_wait <= 1'b1;
			end
			htde_q <= htde && hcr[1];
			if (htde && hcr[1] && !htde_q) rq[8'h62 >> 1] = 1'b1;

			req <= rq;
		end
	end

endmodule
