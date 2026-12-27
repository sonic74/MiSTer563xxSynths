// DSP56303 on-chip peripherals as used by the Virus A firmware:
// interrupt controller, HI08 (host side as FIFOs), ESSI0/ESSI1, triple timer, misc control registers.
// Behaviour follows gearmulator's peripheral models.

module dsp56303_periph #(
	parameter int HOST_FIFO_AW = 9        // log2 depth of host FIFOs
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
	input  logic        timer_tick,         // timer input clock (DSP clock / 2)

	// audio
	output logic [23:0] audio_l,
	output logic [23:0] audio_r,
	output logic        audio_strobe,       // new frame
	input  logic [23:0] audio_in_l,
	input  logic [23:0] audio_in_r,

	// host side of HI08
	input  logic        host_rx_wr,         // host -> DSP word, bit 24 set: host flag entry (HF1:HF0 in bits 1:0)
	input  logic [24:0] host_rx_data,
	output logic        host_rx_full,
	output logic [HOST_FIFO_AW:0] host_rx_count,
	input  logic        host_tx_rd,         // DSP -> host word
	output logic [23:0] host_tx_data,
	output logic        host_tx_empty,
	output logic [1:0]  host_flags_out,     // HF2, HF3 (DSP -> host)
	output logic [23:0] dbg_iprp,
	output logic [23:0] dbg_iprc
);

	wire rd = ce && io_rd && !io_space;
	wire wr = ce && io_wr && !io_space;
	wire [23:0] wa = {17'h1ffff, io_addr};
	wire [23:0] ra = {17'h1ffff, io_raddr};

	//==============================================================================================
	// misc registers
	//==============================================================================================
	logic [23:0] iprc, iprp, pctl, bcr, dcr, aar0, aar1, aar2, aar3, ogdb;
	logic [5:0]  pcrc, prrc, pdrc, pcrd, prrd, pdrd;
	assign dbg_iprp = iprp;
	assign dbg_iprc = iprc;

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
	end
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
	logic [24:0] rxf [FD];
	logic [1:0]  hf01;
	logic [HOST_FIFO_AW-1:0] rxf_wp, rxf_rp;
	logic [HOST_FIFO_AW:0]   rxf_cnt;
	// DSP -> host FIFO
	logic [23:0] txf [FD];
	logic [HOST_FIFO_AW-1:0] txf_wp, txf_rp;
	logic [HOST_FIFO_AW:0]   txf_cnt;

	wire rx_head_flag = (rxf_cnt != 0) && rxf[rxf_rp][24];
	wire rx_empty = (rxf_cnt == 0) || rx_head_flag;
	wire tx_full  = (txf_cnt == FD);
	logic        htx_full;          // HTX register holds a word not yet moved into the FIFO
	logic [23:0] htx_reg;
	wire htde     = !htx_full;
	wire [23:0] hsr = {19'd0, hf01[1], hf01[0], 1'b0, htde, !rx_empty};

	assign host_rx_full  = (rxf_cnt == FD);
	assign host_rx_count = rxf_cnt;
	assign host_tx_empty = (txf_cnt == 0);
	assign host_tx_data  = txf[txf_rp];
	assign host_flags_out = hcr[4:3];

	wire hrx_pop  = (rd && wa == 24'hffffc6 && !rx_empty) || rx_head_flag;
	wire htx_wr   = wr && wa == 24'hffffc7;
	wire htx_push = htx_full && !tx_full;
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
		end
	end

	//==============================================================================================
	// sequential: registers, ESSI, timers, interrupt requests
	//==============================================================================================
	always_ff @(posedge clk) begin
		req <= 64'd0;
		audio_strobe <= 1'b0;
		if (rst) begin
			iprc <= 0; iprp <= 0; pctl <= 0; bcr <= 0; dcr <= 0; aar0 <= 0; aar1 <= 0; aar2 <= 0; aar3 <= 0; ogdb <= 0;
			pcrc <= 0; prrc <= 0; pdrc <= 0; pcrd <= 0; prrd <= 0; pdrd <= 0;
			hcr <= 0; hpcr <= 0; hddr <= 0; hdr <= 0; hbar <= 0;
			hi_rx_wait <= 1'b0; htde_q <= 1'b0;
			for (int i = 0; i < 2; i++) es[i] <= '0;
			for (int i = 0; i < 3; i++) begin tcsr[i] <= 0; tlr[i] <= 0; tcpr[i] <= 0; tcr[i] <= 0; end
			tplr <= 0; tpcr <= 0;
			frame_l <= 0; frame_r <= 0;
			audio_l <= 0; audio_r <= 0;
		end else if (ce) begin
			logic [63:0] rq;
			rq = 64'd0;

			//--------------------------------------------------------------------------------------
			// writes
			//--------------------------------------------------------------------------------------
			if (wr) begin
				case (wa)
					24'hffffff: iprc <= io_wdata;
					24'hfffffe: iprp <= io_wdata;
					24'hfffffd: pctl <= io_wdata;
					24'hfffffc: ogdb <= io_wdata;
					24'hfffffb: bcr <= io_wdata;
					24'hfffffa: dcr <= io_wdata;
					24'hfffff9: aar0 <= io_wdata;
					24'hfffff8: aar1 <= io_wdata;
					24'hfffff7: aar2 <= io_wdata;
					24'hfffff6: aar3 <= io_wdata;
					24'hffffc2: hcr <= io_wdata;
					24'hffffc4: hpcr <= io_wdata;
					24'hffffc5: hbar <= io_wdata;
					24'hffffc8: hddr <= io_wdata;
					24'hffffc9: hdr <= io_wdata;
					24'hffffbf: pcrc <= io_wdata[5:0];
					24'hffffbe: prrc <= io_wdata[5:0];
					24'hffffbd: pdrc <= io_wdata[5:0];
					24'hffffaf: pcrd <= io_wdata[5:0];
					24'hffffae: prrd <= io_wdata[5:0];
					24'hffffad: pdrd <= io_wdata[5:0];
					24'hffff83: tplr <= io_wdata;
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
						if (ti == 2'd0) es[e].tx0 <= io_wdata;
						if (ti == 2'd1) es[e].tx1 <= io_wdata;
						if (ti == 2'd2) es[e].tx2 <= io_wdata;
						// written bits mirror TE bits: TE0 = bit 2, TE1 = bit 1, TE2 = bit 0
						wn = es[e].written | (3'b100 >> ti);
						es[e].written <= wn;
						if (wn == es[e].crb[TE0:TE2]) begin
							es[e].sr[TUE] <= 1'b0;
							es[e].sr[TDE] <= 1'b0;
						end
					end
					if (wa == base + 24'h9) es[e].tsr <= io_wdata;
					if (wa == base + 24'h8) es[e].rx <= io_wdata;
					if (wa == base + 24'h7) es[e].sr <= io_wdata;
					if (wa == base + 24'h6) es[e].crb <= io_wdata;
					if (wa == base + 24'h5) es[e].cra <= io_wdata;
					if (wa == base + 24'h4) es[e].tsma <= io_wdata;
					if (wa == base + 24'h3) es[e].tsmb <= io_wdata;
					if (wa == base + 24'h2) es[e].rsma <= io_wdata;
					if (wa == base + 24'h1) es[e].rsmb <= io_wdata;
				end
				// timers
				for (int t = 0; t < 3; t++) begin
					logic [23:0] base;
					base = 24'hffff8f - 24'(t * 4);
					if (wa == base) begin
						logic [23:0] v;
						logic [3:0] m;
						v = io_wdata;
						m = io_wdata[7:4];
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
					if (wa == base - 24'd1) tlr[t] <= io_wdata;
					if (wa == base - 24'd2) tcpr[t] <= io_wdata;
					if (wa == base - 24'd3) tcr[t] <= io_wdata;
				end
			end

			// ESSI RX read clears RDF/ROE
			for (int e = 0; e < 2; e++) begin
				if (rd && wa == (e ? 24'hffffa8 : 24'hffffb8) && es[e].crb[RE]) begin
					es[e].rx_full <= 1'b0;
					es[e].sr[RDF] <= 1'b0;
					es[e].sr[ROE] <= 1'b0;
				end
			end

			//--------------------------------------------------------------------------------------
			// ESSI slot processing
			//--------------------------------------------------------------------------------------
			if (slot_tick) begin
				for (int e = 0; e < 2; e++) begin
					logic [2:0] tem;
					logic [4:0] dc;
					logic [4:0] ns;
					logic tue;
					tem = es[e].crb[TE0:TE2];
					dc = es[e].cra[16:12];
					// TX
					if (tem != 3'd0) begin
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
					if (es[e].crb[RE]) begin
						logic roe;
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
