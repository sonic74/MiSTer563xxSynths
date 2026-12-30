// Flash of the Microwave II (2 x Am29F010, interleaved to 16 bits) and its copy on the SD card.
// The firmware keeps its sounds in a small file system in the last three 32 KB sectors ($128000-$13ffff). The commands the firmware uses are
// carried out on the image in DDR3: program a word (bits only go from 1 to 0) and erase a sector; the CPU waits meanwhile, so the status
// polling behind it sees a finished chip at once.
// Sound file (OSD "My sounds"): 193 blocks of 512 bytes, block 0 = "MWXT FLASH 1" and zeros, then the 96 KB. It is loaded when it is chosen
// and after a new firmware image. A file with only zeros is new and gets the current sounds; anything else is refused and never written.
// The card is written only after the firmware has changed the flash: a second after the last change the changed blocks, each read back.
module mw_flash #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk, reset,          // power on only
	input  logic        rom_loaded,
	output logic        hold,                // keep the synthesizer in reset: the flash content is being replaced
	// writes of the CPU, held until ack
	input  logic        w_req,
	input  logic        w_word,
	input  logic [17:1] w_addr,
	input  logic [15:0] w_data,
	output logic        w_ack,
	// memory port of mw_rom: 8 bytes, byte n of the image in bits 8n+7:8n
	output logic        m_req, m_we,
	output logic [17:3] m_addr,
	output logic [7:0]  m_be,
	output logic [63:0] m_wd,
	input  logic [63:0] m_rd,
	input  logic        m_ack,
	// MiSTer block device
	input  logic        img_mounted, img_readonly,
	input  logic [63:0] img_size,
	output logic [31:0] sd_lba,
	output logic        sd_rd, sd_wr,
	input  logic        sd_ack,
	input  logic [8:0]  sd_buff_addr,
	input  logic [7:0]  sd_buff_dout,
	output logic [7:0]  sd_buff_din,
	input  logic        sd_buff_wr,
	// what happened, one clock pulses
	output logic        ev_loaded, ev_new, ev_saved, ev_bad, ev_nofile, ev_error,
	output logic        pending              // changes not on the card yet
);
	localparam logic [7:0] LAST = 8'd192;
	//------------------------------------------------------------------------------------------------
	// commands of the CPU
	//------------------------------------------------------------------------------------------------
	typedef enum logic [2:0] { C_IDLE, C_READ, C_PROG, C_ERASE, C_ACK } cst_t;
	cst_t cst;
	logic [2:0]  seq;                        // 0: nothing, 1: AA, 2: AA 55, 3: 80, 4: 80 AA, 5: 80 AA 55, 6: A0 (program)
	logic        c_req, c_we, c_ack; logic [17:3] c_addr; logic [7:0] c_be; logic [63:0] c_wd;
	logic [17:1] pa; logic [15:0] pd;
	logic        ch_prog, ch_erase;          // changed: the block / sector of pa
	wire a555 = w_addr[11:1] == 11'h555, a2aa = w_addr[11:1] == 11'h2aa;       // command addresses $AAA, $554
	wire [7:0] wd8 = w_data[7:0];
	always_ff @(posedge clk) begin
		w_ack <= 1'b0; ch_prog <= 1'b0; ch_erase <= 1'b0;
		case (cst)
			C_IDLE: if (w_req && !w_ack) begin
				pa <= w_addr; pd <= w_data; cst <= C_ACK; seq <= 3'd0;
				if (w_word) begin
					if (seq == 3'd6) begin c_req <= 1'b1; c_we <= 1'b0; c_addr <= w_addr[17:3]; cst <= C_READ; end
					else if (seq == 3'd5 && wd8 == 8'h30) begin
						c_req <= 1'b1; c_we <= 1'b1; c_addr <= {w_addr[17:15], 12'd0}; c_be <= 8'hff; c_wd <= '1; cst <= C_ERASE;
					end
					else if (wd8 == 8'haa && a555 && (seq == 3'd0 || seq == 3'd3)) seq <= seq + 3'd1;
					else if (wd8 == 8'h55 && a2aa && (seq == 3'd1 || seq == 3'd4)) seq <= seq + 3'd1;
					else if (wd8 == 8'h80 && a555 && seq == 3'd2) seq <= 3'd3;
					else if (wd8 == 8'ha0 && a555 && seq == 3'd2) seq <= 3'd6;
				end
			end
			C_READ: if (c_ack) begin                                                  // bits can only be cleared
				logic [15:0] o, v;
				o = 16'(m_rd >> {pa[2:1], 4'd0});
				v = {o[7:0], o[15:8]} & pd;
				c_we <= 1'b1; c_wd <= {4{v[7:0], v[15:8]}}; c_be <= 8'd3 << {pa[2:1], 1'b0}; cst <= C_PROG;
			end
			C_PROG: if (c_ack) begin c_req <= 1'b0; ch_prog <= 1'b1; cst <= C_ACK; end
			C_ERASE: if (c_ack) begin
				c_addr[14:3] <= c_addr[14:3] + 12'd1;
				if (&c_addr[14:3]) begin c_req <= 1'b0; ch_erase <= 1'b1; cst <= C_ACK; end
			end
			default: begin w_ack <= 1'b1; cst <= C_IDLE; end
		endcase
		if (reset) begin cst <= C_IDLE; seq <= 3'd0; c_req <= 1'b0; end
	end

	//------------------------------------------------------------------------------------------------
	// memory port: the CPU first
	//------------------------------------------------------------------------------------------------
	logic        s_req, s_we, s_ack; logic [17:3] s_addr; logic [63:0] s_wd;
	logic        own, own_s;                                                          // an access runs / it is the one of the SD part
	always_ff @(posedge clk) begin
		c_ack <= 1'b0; s_ack <= 1'b0;
		if (!own) begin
			if (c_req && !c_ack) begin own <= 1'b1; own_s <= 1'b0; m_req <= 1'b1; m_we <= c_we; m_addr <= c_addr; m_be <= c_be; m_wd <= c_wd; end
			else if (s_req && !s_ack) begin own <= 1'b1; own_s <= 1'b1; m_req <= 1'b1; m_we <= s_we; m_addr <= s_addr; m_be <= 8'hff; m_wd <= s_wd; end
		end else if (m_ack) begin own <= 1'b0; m_req <= 1'b0; if (own_s) s_ack <= 1'b1; else c_ack <= 1'b1; end
		if (reset) begin own <= 1'b0; m_req <= 1'b0; end
	end

	//------------------------------------------------------------------------------------------------
	// SD card
	//------------------------------------------------------------------------------------------------
	typedef enum logic [3:0] { IDLE, SDREQ, SDRUN, CHECK, TOMEM, TOMEM2, SCAN, FROMMEM, FROMMEM2, FILLHDR, NEXTW } state_t;
	state_t state;
	enum logic [2:0] { HEAD, LOAD, ZCHK, WRITE, VERIFY } op;
	(* ramstyle = "M10K, no_rw_check" *) logic [7:0] sbuf [512];
	logic [8:0]  b_ra, b_wa; logic [7:0] b_wd, bq; logic b_we;
	always_ff @(posedge clk) begin if (b_we) sbuf[b_wa] <= b_wd; bq <= sbuf[b_ra]; end
	logic [191:0] dirty; logic dany;
	logic [7:0]  blk;                                                                 // block of the file
	logic [9:0]  n;
	logic [63:0] sh;
	logic        have, ro, bad, im_q, mnt_pend, mnt_ok, mnt_ro, mnt_none, rl_q, reload, newfile, good, zero, hdr, ack_q, wrote, lost, retry;
	logic [9:0]  got; logic [27:0] tmr; logic [26:0] quiet;
	assign sd_lba = {24'd0, blk};
	assign sd_buff_din = bq;
	assign b_ra = (state == TOMEM || state == TOMEM2) ? n[8:0] : sd_buff_addr;
	wire [17:3] base = 15'h5000 + 15'({blk - 8'd1, 6'd0});                             // $28000 + 512 * (block - 1)
	assign pending = dany || newfile;
	function automatic logic [7:0] magic(input logic [8:0] i);
		logic [95:0] t; t = "MWXT FLASH 1";
		magic = i < 9'd12 ? 8'(t >> (8 * (4'd11 - i[3:0]))) : 8'd0;
	endfunction
	// the comparison looks at the address of the clock before, as the buffer does
	logic [8:0] aq; always_ff @(posedge clk) aq <= sd_buff_addr;
	// bits of the changed blocks
	wire in_fs = pa[17:15] >= 3'd5;
	wire [7:0] pblk = {2'(pa[17:15] - 3'd5), pa[14:9]};
	logic d_clr, d_all;
	always_ff @(posedge clk) begin
		dany <= |dirty;
		if (d_clr) dirty[8'(blk - 8'd1)] <= 1'b0;
		if (state == IDLE && (mnt_pend || reload)) dirty <= '0;                       // another file or another image: its content counts
		if (d_all) dirty <= '1;
		if (ch_prog && in_fs) dirty[pblk] <= 1'b1;
		if (ch_erase && in_fs) for (int i = 0; i < 64; i++) dirty[{pblk[7:6], 6'(i)}] <= 1'b1;
		if (reset) begin dirty <= '0; dany <= 1'b0; end
	end

	always_ff @(posedge clk) begin
		{ev_loaded, ev_new, ev_saved, ev_bad, ev_nofile, ev_error} <= '0;
		b_we <= 1'b0; d_clr <= 1'b0; d_all <= 1'b0; ack_q <= sd_ack; rl_q <= rom_loaded;
		im_q <= img_mounted;
		if (img_mounted) begin mnt_ro <= img_readonly; mnt_ok <= img_size == 64'd98816; mnt_none <= img_size == 64'd0; end
		if (im_q && !img_mounted) mnt_pend <= 1'b1;                                     // once per file
		if (rom_loaded && !rl_q && have) reload <= 1'b1;
		if (ch_prog || ch_erase) begin quiet <= 27'(CLK_HZ); lost <= 1'b1; retry <= 1'b1; end
		else if (quiet != 0) quiet <= quiet - 27'd1;
		case (state)
			IDLE: begin
				hold <= 1'b0; blk <= 8'd0; op <= HEAD;
				if (mnt_pend && !rom_loaded) ;                                         // wait for the firmware image
				else if (mnt_pend) begin
					mnt_pend <= 1'b0;
					have <= 1'b0; newfile <= 1'b0; bad <= !mnt_ok && !mnt_none; ro <= mnt_ro; lost <= 1'b0; reload <= 1'b0;
					if (mnt_ok) begin hold <= 1'b1; state <= SDREQ; end else if (!mnt_none) ev_bad <= 1'b1;
				end else if (reload) begin reload <= 1'b0; if (have) begin hold <= 1'b1; state <= SDREQ; end end
				else if (quiet == 0 && !ch_prog && !ch_erase) begin
					if (lost && !have) begin lost <= 1'b0; if (bad) ev_bad <= 1'b1; else ev_nofile <= 1'b1; end
					else if (have && rom_loaded && (dany || newfile) && retry) begin
						lost <= 1'b0;
						if (ro) begin ev_error <= 1'b1; retry <= 1'b0; end else begin blk <= 8'd1; wrote <= 1'b0; state <= SCAN; end
					end
				end
			end
			SDREQ: if (!sd_ack && !ack_q) begin
				sd_rd <= op != WRITE; sd_wr <= op == WRITE; good <= 1'b1; zero <= 1'b1; hdr <= 1'b1; got <= 10'd0; tmr <= '1; state <= SDRUN;
			end
			SDRUN: begin
				if (sd_ack) begin sd_rd <= 1'b0; sd_wr <= 1'b0; end
				if (sd_ack && sd_buff_wr && op != WRITE) begin
					got <= got + 10'd1;
					if (sd_buff_dout != 8'd0) zero <= 1'b0;
					if (sd_buff_dout != magic(aq)) hdr <= 1'b0;
					if (op == VERIFY) begin if (sd_buff_dout != bq) good <= 1'b0; end
					else begin b_we <= 1'b1; b_wa <= aq; b_wd <= sd_buff_dout; end
				end
				tmr <= tmr - 28'd1;
				if (ack_q && !sd_ack) state <= CHECK;
				else if (tmr == 28'd0) begin sd_rd <= 1'b0; sd_wr <= 1'b0; good <= 1'b0; got <= 10'd0; state <= CHECK; end
			end
			CHECK: begin
				n <= 10'd0;
				if (op == WRITE) begin if (good) begin op <= VERIFY; state <= SDREQ; end else begin ev_error <= 1'b1; retry <= 1'b0; state <= IDLE; end end
				else if (op == VERIFY) begin
					if (good && got == 10'd512) begin wrote <= 1'b1; state <= NEXTW; end
					else begin ev_error <= 1'b1; retry <= 1'b0; if (blk != 8'd0) d_all <= 1'b1; state <= IDLE; end   // tried again with the next change
				end else if (got != 10'd512) begin bad <= 1'b1; have <= 1'b0; ev_bad <= 1'b1; state <= IDLE; end
				else case (op)
					HEAD: if (hdr) begin op <= LOAD; blk <= 8'd1; state <= SDREQ; end
						else if (zero) begin op <= ZCHK; blk <= 8'd1; state <= SDREQ; end
						else begin bad <= 1'b1; have <= 1'b0; ev_bad <= 1'b1; state <= IDLE; end
					LOAD: state <= TOMEM;
					default: if (!zero) begin bad <= 1'b1; have <= 1'b0; ev_bad <= 1'b1; state <= IDLE; end
						else if (blk == LAST) begin have <= 1'b1; newfile <= 1'b1; retry <= 1'b1; d_all <= 1'b1; ev_new <= 1'b1; state <= IDLE; end
						else begin blk <= blk + 8'd1; state <= SDREQ; end
				endcase
			end
			// block -> memory: bytes n are collected, every 8th step writes
			TOMEM: state <= TOMEM2;
			TOMEM2: begin
				if (s_req) begin
					if (s_ack) begin
						s_req <= 1'b0;
						if (n == 10'd512) begin
							if (blk == LAST) begin have <= 1'b1; ev_loaded <= 1'b1; state <= IDLE; end else begin blk <= blk + 8'd1; state <= SDREQ; end
						end else state <= TOMEM;
					end
				end else begin
					sh <= {bq, sh[63:8]}; n <= n + 10'd1;
					if (n[2:0] == 3'd7) begin s_req <= 1'b1; s_we <= 1'b1; s_addr <= base + 15'(n[8:3]); s_wd <= {bq, sh[63:8]}; end
					else state <= TOMEM;
				end
			end
			// changed blocks -> card; the header of a new file comes last
			SCAN: begin
				n <= 10'd0; op <= WRITE;
				if (mnt_pend) state <= IDLE;
				else if (dirty[8'(blk - 8'd1)]) begin d_clr <= 1'b1; state <= FROMMEM; end
				else state <= NEXTW;
			end
			FROMMEM: begin s_req <= 1'b1; s_we <= 1'b0; s_addr <= base + 15'(n[8:3]);
				if (s_ack && s_req) begin s_req <= 1'b0; sh <= m_rd; state <= FROMMEM2; end end
			FROMMEM2: begin
				b_we <= 1'b1; b_wa <= n[8:0]; b_wd <= sh[7:0]; sh <= {8'd0, sh[63:8]}; n <= n + 10'd1;
				if (n[2:0] == 3'd7) state <= (n == 10'd511) ? SDREQ : FROMMEM;
			end
			FILLHDR: begin b_we <= 1'b1; b_wa <= n[8:0]; b_wd <= magic(n[8:0]); n <= n + 10'd1; if (n == 10'd511) state <= SDREQ; end
			NEXTW: begin
				n <= 10'd0; op <= WRITE;
				if (blk == 8'd0) begin newfile <= 1'b0; ev_saved <= 1'b1; state <= IDLE; end
				else if (blk != LAST) begin blk <= blk + 8'd1; state <= SCAN; end
				else if (newfile) begin blk <= 8'd0; state <= FILLHDR; end
				else begin ev_saved <= wrote; state <= IDLE; end
			end
			default: state <= IDLE;
		endcase
		if (reset) begin
			state <= IDLE; have <= 1'b0; bad <= 1'b0; ro <= 1'b0; im_q <= 1'b0; mnt_pend <= 1'b0; sd_rd <= 1'b0; sd_wr <= 1'b0; s_req <= 1'b0; hold <= 1'b0;
			newfile <= 1'b0; reload <= 1'b0; lost <= 1'b0; retry <= 1'b1; quiet <= 27'd0;
		end
	end
endmodule
