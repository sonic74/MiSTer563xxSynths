// MC68331 peripherals as the Microwave II firmware uses them (behaviour after gearmulator's mc68k models, interrupts level sensitive as on the chip):
//   SIM  $ffa00-$ffa7f: registers kept, SYNCR reads "locked", port E/F
//   GPT  $ff900-$ff93f: TCNT (Fsys/4), output compares 1-4 with flags and interrupts, port GP
//   QSM  $ffc00-$ffdff: SCI (MIDI, bytes in and out), QSPI (front panel PIC, see mw_pic), port QS (bit 3 = DSP reset)
// Accesses are 8 or 16 bit (the bus splits longs), register addresses are the low 20 bits.
module mw_uc_periph #(
	parameter int CLK_HZ = 72_000_000,
	parameter int FSYS_HZ = 20_971_520
)(
	input  logic        clk,
	input  logic        rst,

	input  logic        p_req,            // one cycle
	input  logic        p_we,
	input  logic        p_word,           // 16 bit (address even), else 8 bit
	input  logic [19:0] p_addr,
	input  logic [15:0] p_wdata,
	output logic [15:0] p_rdata,          // valid with p_req (combinational)

	// interrupts to the CPU
	output logic [2:0]  irq_level,
	output logic [7:0]  irq_vector,

	// SCI
	input  logic        sci_rx_valid,     // received byte
	input  logic [7:0]  sci_rx_data,
	output logic        sci_tx_valid,     // byte to send (at the SCI baud rate)
	output logic [7:0]  sci_tx_data,

	// QSPI to the front panel: the word of queue entry idx goes out, the panel may write the receive RAM
	output logic        spi_tx,
	output logic [3:0]  spi_idx,
	output logic [15:0] spi_data,
	input  logic        spi_rx_we,
	input  logic [3:0]  spi_rx_idx,
	input  logic [15:0] spi_rx_data,

	output logic        dsp_reset         // port QS bit 3 driven low
);
	// Fsys tick
	logic [31:0] facc;
	logic        ft;
	always_ff @(posedge clk) begin
		ft <= 1'b0;
		if (rst) facc <= 0;
		else if (facc + FSYS_HZ >= CLK_HZ) begin facc <= facc + FSYS_HZ - CLK_HZ; ft <= 1'b1; end
		else facc <= facc + FSYS_HZ;
	end

	wire wr = p_req && p_we;
	wire rd = p_req && !p_we;
	wire in_gpt = p_addr[19:6] == 14'h3fe4;        // ff900-ff93f
	wire in_sim = p_addr[19:7] == 13'h1ff4;        // ffa00-ffa7f
	wire in_qsm = p_addr[19:9] == 11'h7fe;         // ffc00-ffdff
	// byte write helper: a 16 bit register at even address a gets byte or word writes
	function automatic logic [15:0] wmerge(input logic [15:0] old, input logic [19:0] a);
		if (p_word) wmerge = p_wdata;
		else if (!a[0]) wmerge = {p_wdata[7:0], old[7:0]};
		else wmerge = {old[15:8], p_wdata[7:0]};
	endfunction
	// byte lane of a read
	function automatic logic [15:0] rlane(input logic [15:0] v);
		rlane = p_word ? v : (p_addr[0] ? {8'd0, v[7:0]} : {8'd0, v[15:8]});
	endfunction

	//==============================================================================================
	// SIM: plain register file, SYNCR bit 3 (lock) set, ports E/F
	//==============================================================================================
	logic [7:0] simr [128];
	initial begin
		for (int i = 0; i < 128; i++) simr[i] = 8'd0;
		simr[7'h04] = 8'h3f;                                  // SYNCR $3f00
		simr[7'h23] = 8'h0f;                                  // PICR $000f
	end
	logic [7:0] porte, portf;

	//==============================================================================================
	// GPT
	//==============================================================================================
	logic [15:0] gpt_icr, tmsk1, tflg1, tcnt;
	logic [15:0] toc [4];
	logic [7:0]  gptr [64];                // everything else
	initial for (int i = 0; i < 64; i++) gptr[i] = 8'd0;
	logic [7:0]  ddrgp, portgp;
	logic [1:0]  pre;                      // Fsys / 4
	logic [3:0]  ocev;                     // compare matched this tick

	//==============================================================================================
	// QSM
	//==============================================================================================
	logic [15:0] qsmcr, qtest, sccr0, sccr1, scsr;
	logic [7:0]  qilr, qivr;
	logic [7:0]  portqs, pqspar, ddrqs;
	logic [15:0] spcr0, spcr1, spcr2;
	logic [7:0]  spcr3, spsr;
	logic [15:0] rxram [16], txram [16];
	logic [7:0]  cmdram [16];
	// SCI
	logic [7:0]  scrx, sctx;
	logic        tx_full, tx_busy;         // data register full, shifter busy
	logic [7:0]  tx_sh;
	logic [19:0] tx_cnt;
	// QSPI
	logic [4:0]  qnext;                    // next queue entry, 16 = idle
	logic [4:0]  qcur;                     // entry in flight, 16 = none
	logic [19:0] qdelay;                   // Fsys cycles until the slot ends
	logic        qrun;

	function automatic logic [19:0] qspi_word(input logic [3:0] i);
		logic [19:0] spbr, bits, dsckl, dtl, t_bef, t_aft, t;
		spbr = {12'd0, spcr0[7:0]};
		bits = spcr0[13:10] == 4'd0 ? 20'd16 : {16'd0, spcr0[13:10]};
		dsckl = {13'd0, spcr1[14:8]};
		dtl = {12'd0, spcr1[7:0]};
		t_bef = cmdram[i][4] ? (dsckl != 0 ? dsckl : 20'd128) : spbr;
		t_aft = cmdram[i][5] ? 20'd32 * (dtl != 0 ? dtl : 20'd256) : 20'd17;
		t = t_bef + bits * 20'd2 * spbr + t_aft;
		qspi_word = t < 20'd64 ? 20'd64 : t;
	endfunction

	//==============================================================================================
	// read
	//==============================================================================================
	always_comb begin
		logic [19:0] a;
		logic [15:0] v;
		a = {p_addr[19:1], 1'b0};
		v = 16'd0;
		if (in_sim) begin
			v = {simr[a[6:0]], simr[a[6:0] + 7'd1]};
			if (a == 20'hffa04) v[3] = 1'b1;                 // SYNCR: locked
			if (a == 20'hffa10 || a == 20'hffa12) v = {porte, porte};
			if (a == 20'hffa18 || a == 20'hffa1a) v = {portf, portf};
		end else if (in_gpt) begin
			v = {gptr[a[5:0]], gptr[a[5:0] + 6'd1]};
			case (a)
				20'hff904: v = gpt_icr;
				20'hff906: v = {ddrgp, portgp};
				20'hff90a: v = tcnt;
				20'hff914: v = toc[0]; 20'hff916: v = toc[1]; 20'hff918: v = toc[2]; 20'hff91a: v = toc[3];
				20'hff920: v = tmsk1;
				20'hff922: v = tflg1;
				default: ;
			endcase
		end else if (in_qsm) begin
			case (a)
				20'hffc00: v = qsmcr;
				20'hffc02: v = qtest;
				20'hffc04: v = {qilr, qivr};
				20'hffc08: v = sccr0;
				20'hffc0a: v = sccr1;
				20'hffc0c: v = scsr;
				20'hffc0e: v = {8'd0, scrx};
				20'hffc14: v = {8'd0, (portqs & ddrqs) | (~ddrqs & 8'h08)};   // QS3 as input: the DSP is out of reset
				20'hffc16: v = {pqspar, ddrqs};
				20'hffc18: v = spcr0;
				20'hffc1a: v = spcr1;
				20'hffc1c: v = spcr2;
				20'hffc1e: v = {spcr3, spsr};
				default: begin
					if (a[8:5] == 4'h8) v = rxram[a[4:1]];
					else if (a[8:5] == 4'h9) v = txram[a[4:1]];
					else if (a[8:4] == 5'h14) v = {cmdram[{a[3:1], 1'b0}], cmdram[{a[3:1], 1'b1}]};
				end
			endcase
		end
		p_rdata = rlane(v);
	end

	//==============================================================================================
	// interrupts (level): GPT output compares, SCI, QSPI
	//==============================================================================================
	always_comb begin
		logic [2:0] l;
		irq_level = 3'd0; irq_vector = 8'h0f;
		// SCI
		l = qilr[2:0];
		if ((sccr1[5] && scsr[6]) || (sccr1[7] && scsr[8]) || (sccr1[6] && scsr[7]))
			if (l > irq_level) begin irq_level = l; irq_vector = {qivr[7:1], 1'b0}; end
		// QSPI
		l = qilr[5:3];
		if (spcr2[15] && spsr[7] && l > irq_level) begin irq_level = l; irq_vector = {qivr[7:1], 1'b1}; end
		// GPT output compares (OC1 first)
		l = gpt_icr[10:8];
		for (int i = 3; i >= 0; i--)
			if (tmsk1[11 + i] && tflg1[11 + i] && l >= irq_level && l != 3'd0) begin irq_level = l; irq_vector = {gpt_icr[7:4], 4'd4 + 4'(i)}; end
	end

	assign dsp_reset = ddrqs[3] && !portqs[3];

	//==============================================================================================
	// sequential
	//==============================================================================================
	logic qstart;                              // (re)start the queue at NEWQP
	logic qstart0;                             // wrap to entry 0
	always_ff @(posedge clk) begin
		sci_tx_valid <= 1'b0; spi_tx <= 1'b0;
		if (rst) begin
			porte <= 0; portf <= 0;
			gpt_icr <= 0; tmsk1 <= 0; tflg1 <= 0; tcnt <= 0; pre <= 0; ddrgp <= 0; portgp <= 0;
			for (int i = 0; i < 4; i++) toc[i] <= 16'hffff;
			qsmcr <= 0; qtest <= 0; sccr0 <= 16'h0004; sccr1 <= 0; scsr <= 16'h0180; qilr <= 8'h00; qivr <= 8'h0f;
			portqs <= 0; pqspar <= 0; ddrqs <= 0;
			spcr0 <= 16'h0104; spcr1 <= 16'h0404; spcr2 <= 0; spcr3 <= 0; spsr <= 0;
			for (int i = 0; i < 16; i++) begin rxram[i] <= 0; txram[i] <= 0; cmdram[i] <= 0; end
			scrx <= 0; sctx <= 0; tx_full <= 0; tx_busy <= 0; tx_cnt <= 0;
			qnext <= 5'd16; qcur <= 5'd16; qdelay <= 0; qrun <= 0; qstart <= 0; qstart0 <= 0;
		end else begin
			qstart <= 1'b0; qstart0 <= 1'b0;
			//--------------------------------------------------------------------------------------
			// writes
			//--------------------------------------------------------------------------------------
			if (wr && in_sim) begin
				if (p_word) begin simr[p_addr[6:0]] <= p_wdata[15:8]; simr[p_addr[6:0] + 7'd1] <= p_wdata[7:0]; end
				else simr[p_addr[6:0]] <= p_wdata[7:0];
				if (p_addr == 20'hffa11 || p_addr == 20'hffa13 || ({p_addr[19:1], 1'b0} == 20'hffa10 && p_word))
					porte <= (porte & ~(simr[7'h15] & ~simr[7'h17])) | (p_wdata[7:0] & simr[7'h15] & ~simr[7'h17]);
				if (p_addr == 20'hffa19 || p_addr == 20'hffa1b || ({p_addr[19:1], 1'b0} == 20'hffa18 && p_word))
					portf <= (portf & ~(simr[7'h1d] & ~simr[7'h1f])) | (p_wdata[7:0] & simr[7'h1d] & ~simr[7'h1f]);
			end
			if (wr && in_gpt) begin
				logic [19:0] a;
				a = {p_addr[19:1], 1'b0};
				if (p_word) begin gptr[p_addr[5:0]] <= p_wdata[15:8]; gptr[p_addr[5:0] + 6'd1] <= p_wdata[7:0]; end
				else gptr[p_addr[5:0]] <= p_wdata[7:0];
				case (a)
					20'hff904: gpt_icr <= wmerge(gpt_icr, p_addr);
					20'hff906: begin
						logic [15:0] v;
						v = wmerge({ddrgp, portgp}, p_addr);
						if (p_word || !p_addr[0]) ddrgp <= v[15:8];
						if (p_word || p_addr[0]) portgp <= (portgp & ~v[15:8]) | (v[7:0] & v[15:8]);
					end
					20'hff914: toc[0] <= wmerge(toc[0], p_addr);
					20'hff916: toc[1] <= wmerge(toc[1], p_addr);
					20'hff918: toc[2] <= wmerge(toc[2], p_addr);
					20'hff91a: toc[3] <= wmerge(toc[3], p_addr);
					20'hff920: tmsk1 <= wmerge(tmsk1, p_addr);
					20'hff922: tflg1 <= wmerge(tflg1, p_addr);            // as gearmulator: the value is stored
					default: ;
				endcase
			end
			if (wr && in_qsm) begin
				logic [19:0] a;
				a = {p_addr[19:1], 1'b0};
				case (a)
					20'hffc00: qsmcr <= wmerge(qsmcr, p_addr);
					20'hffc02: qtest <= wmerge(qtest, p_addr);
					20'hffc04: begin logic [15:0] v; v = wmerge({qilr, qivr}, p_addr); qilr <= v[15:8]; qivr <= v[7:0]; end
					20'hffc08: sccr0 <= wmerge(sccr0, p_addr);
					20'hffc0a: sccr1 <= wmerge(sccr1, p_addr);
					20'hffc0c: ;                                         // SCSR flags are cleared by the read/write sequence below
					20'hffc0e: if (sccr1[3]) begin sctx <= p_word ? p_wdata[7:0] : p_wdata[7:0]; tx_full <= 1'b1; scsr[8] <= 1'b0; scsr[7] <= 1'b0; end
					20'hffc14: if (p_addr[0] || p_word) portqs <= (portqs & ~ddrqs) | (p_wdata[7:0] & ddrqs);
					20'hffc16: begin logic [15:0] v; v = wmerge({pqspar, ddrqs}, p_addr); pqspar <= v[15:8]; ddrqs <= v[7:0]; end
					20'hffc18: spcr0 <= wmerge(spcr0, p_addr);
					20'hffc1a: begin
						logic [15:0] v;
						v = wmerge(spcr1, p_addr);
						spcr1 <= v;
						if (v != spcr1) begin
							qnext <= 5'd16; qcur <= 5'd16; qrun <= 1'b0; spsr[7] <= 1'b1;   // cancel
							if (!spcr1[15] && v[15]) qstart <= 1'b1;
						end
					end
					20'hffc1c: begin
						spcr2 <= wmerge(spcr2, p_addr);
						if ((p_word || p_addr[0]) && spcr1[15]) qstart <= 1'b1;  // writing NEWQP restarts
					end
					20'hffc1e: begin
						logic [15:0] v;
						v = wmerge({spcr3, spsr}, p_addr);
						if (p_word || !p_addr[0]) begin
							if (v[15:8] != spcr3) begin
								qnext <= 5'd16; qcur <= 5'd16; qrun <= 1'b0; spsr[7] <= 1'b1;
								if (!spcr3[0] && v[8]) spsr[5] <= 1'b1;
							end
							spcr3 <= v[15:8];
						end
						if (p_word || p_addr[0]) spsr <= v[7:0];
					end
					default: begin
						if (a[8:5] == 4'h8) rxram[a[4:1]] <= wmerge(rxram[a[4:1]], p_addr);
						else if (a[8:5] == 4'h9) txram[a[4:1]] <= wmerge(txram[a[4:1]], p_addr);
						else if (a[8:4] == 5'h14) begin
							if (p_word) begin cmdram[{a[3:1], 1'b0}] <= p_wdata[15:8]; cmdram[{a[3:1], 1'b1}] <= p_wdata[7:0]; end
							else cmdram[p_addr[3:0]] <= p_wdata[7:0];
						end
					end
				endcase
			end
			// SCI receive: reading SCDR takes the byte
			if (rd && in_qsm && {p_addr[19:1], 1'b0} == 20'hffc0e && scsr[6]) scsr[6] <= 1'b0;

			//--------------------------------------------------------------------------------------
			// GPT: TCNT at Fsys / 4, output compares
			//--------------------------------------------------------------------------------------
			if (ft) begin
				pre <= pre + 2'd1;
				if (pre == 2'd3) begin
					tcnt <= tcnt + 16'd1;
					for (int i = 0; i < 4; i++) if (tcnt + 16'd1 == toc[i]) tflg1[11 + i] <= 1'b1;
				end
			end

			//--------------------------------------------------------------------------------------
			// SCI: receive and transmit (10 bits per byte at Fsys / (32 * SCBR))
			//--------------------------------------------------------------------------------------
			if (sci_rx_valid && sccr1[2]) begin
				scrx <= sci_rx_data;
				if (scsr[6]) scsr[3] <= 1'b1;         // overrun
				scsr[6] <= 1'b1;
			end
			if (ft) begin
				if (tx_busy) begin
					if (tx_cnt != 20'd0) tx_cnt <= tx_cnt - 20'd1;
					else tx_busy <= 1'b0;
				end else if (tx_full) begin
					tx_full <= 1'b0; tx_busy <= 1'b1; scsr[8] <= 1'b1;
					tx_cnt <= 20'd320 * {7'd0, sccr0[12:0]} - 20'd1;
					sci_tx_valid <= 1'b1; sci_tx_data <= sctx;
				end else scsr[7] <= 1'b1;
			end
			if (!sccr1[3]) begin tx_full <= 1'b0; scsr[8] <= 1'b1; end

			//--------------------------------------------------------------------------------------
			// QSPI: queue from NEWQP to ENDQP, one entry per slot (gearmulator's timing)
			//--------------------------------------------------------------------------------------
			if (qstart && spcr0[15] && !spcr3[0]) begin
				spsr[7] <= 1'b0;
				if (qnext == 5'd16) qdelay <= 20'd0;
				qnext <= qstart0 ? 5'd0 : {1'b0, spcr2[3:0]};
				qrun <= 1'b1;
			end else if (qrun && ft) begin
				if (qdelay > 20'd1) qdelay <= qdelay - 20'd1;
				else if (!spcr3[0] && (spcr2[14] || !spsr[7])) begin
					logic fin;
					fin = 1'b0;
					if (qcur != 5'd16) begin
						spsr[3:0] <= qcur[3:0];
						if (qnext > {1'b0, spcr2[11:8]}) fin = 1'b1;
					end
					if (fin) begin
						spsr[7] <= 1'b1;
						qcur <= 5'd16;
						if (!spcr2[14]) begin spcr1[15] <= 1'b0; qrun <= 1'b0; qnext <= 5'd16; end
						else begin
							// wrap: the first entry follows without a gap
							qnext <= spcr2[13] ? {1'b0, spcr2[3:0]} + 5'd1 : 5'd1;
							qcur <= spcr2[13] ? {1'b0, spcr2[3:0]} : 5'd0;
							qdelay <= qspi_word(spcr2[13] ? spcr2[3:0] : 4'd0);
							spi_tx <= 1'b1; spi_idx <= spcr2[13] ? spcr2[3:0] : 4'd0; spi_data <= txram[spcr2[13] ? spcr2[3:0] : 4'd0];
						end
					end else begin
						qdelay <= qspi_word(qnext[3:0]);
						spi_tx <= 1'b1; spi_idx <= qnext[3:0]; spi_data <= txram[qnext[3:0]];
						qcur <= qnext; qnext <= qnext + 5'd1;
					end
				end
			end
			if (spi_rx_we) rxram[spi_rx_idx] <= spi_rx_data;
		end
	end
endmodule
