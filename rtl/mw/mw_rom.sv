// Microwave firmware image (256 KB, the two EPROM halves interleaved) in DDR3 at $30000000, read by the CPU as 16 bit words
// through a direct mapped cache of 1024 lines of 8 bytes. In front of it two lines of the instruction stream: the current one and
// the next one, fetched from the cache ahead of time; words in them are there in the same clock (hit / hit2 / fdata). Download (index 0 and 1): the contents of the two
// flash chips, 128 KB each, in any order: the lower one (even bytes) starts with C0, the upper one with DE; or both interleaved as one file (boot.rom: C0 DE).
module mw_rom (
	input  logic        clk,
	input  logic        reset,
	input  logic        ioctl_download,
	input  logic        ioctl_wr,
	input  logic [15:0] ioctl_index,
	input  logic [26:0] ioctl_addr,
	input  logic [7:0]  ioctl_dout,
	output logic        ioctl_wait,
	output logic        loading,
	output logic        loaded,           // a complete image was loaded
	output logic        bad,              // a file of the wrong size or content
	output logic        need2,            // one half is there, the other one is missing

	input  logic        req,              // held until ack
	input  logic [17:1] addr,
	input  logic        prog,             // instruction word: its line becomes the current one
	output logic        ack,
	output logic [31:0] data,             // the word and the one behind it
	output logic        two,              // both are valid (same line)

	input  logic [17:1] faddr,            // instruction buffer, combinational
	output logic        hit, hit2,        // the word / the word and the one behind it are in the buffer
	output logic [31:0] fdata,
	input  logic        take, take2,      // word / long taken from the buffer in this clock

	// second port, 8 bytes, for mw_flash: byte n of the image in bits 8n+7:8n; held until ack. A write drops the line from the cache.
	input  logic        m_req, m_we,
	input  logic [17:3] m_addr,
	input  logic [7:0]  m_be,
	input  logic [63:0] m_wd,
	output logic [63:0] m_rd,
	output logic        m_ack,

	input  logic        DDRAM_BUSY,
	output logic [7:0]  DDRAM_BURSTCNT,
	output logic [28:0] DDRAM_ADDR,
	input  logic [63:0] DDRAM_DOUT,
	input  logic        DDRAM_DOUT_READY,
	output logic        DDRAM_RD,
	output logic [63:0] DDRAM_DIN,
	output logic [7:0]  DDRAM_BE,
	output logic        DDRAM_WE
);
	assign DDRAM_BURSTCNT = 8'd1;
	wire dl = ioctl_download && ioctl_index[5:0] <= 6'd1;            // the bits above: which of the file extensions, or n of boot<n>.rom
	logic dl_q, pend, waiting;
	logic [17:0] wa; logic [26:0] maxa; logic [7:0] wd;
	typedef enum logic [1:0] { K_NONE, K_LOW, K_UP, K_ALL } kind_t;
	kind_t kind, kn; logic have_lo, have_up;
	assign need2 = have_lo | have_up;
	always_comb begin                                     // from the first two bytes
		kn = kind;
		if (ioctl_addr == 27'd0) kn = ioctl_dout == 8'hc0 ? K_LOW : ioctl_dout == 8'hde ? K_UP : K_NONE;
		else if (ioctl_addr == 27'd1 && kind == K_LOW && ioctl_dout == 8'hde) kn = K_ALL;
	end
	wire fits = kn != K_NONE && ioctl_addr[26:18] == 9'd0 && (kn == K_ALL || !ioctl_addr[17]);
	assign ioctl_wait = pend | (dl && ioctl_wr);
	assign loading = dl;

	// cache: line = 64 bits, tag = address bits 17:13 + valid
	logic [63:0] line_q; logic [5:0] tag_q;
	logic        fill; logic [9:0] fill_i; logic [63:0] fill_d; logic [5:0] fill_t;
	logic [9:0] ri; logic [17:1] ra_q; logic look;
	logic flush, inv, m_wait; logic [9:0] flush_i;
	ram_sdp #(.AW(10), .DW(64)) cdat (.clk, .we(fill), .wa(fill_i), .wd(fill_d), .re(1'b1), .ra(ri), .q(line_q));
	ram_sdp #(.AW(10), .DW(6))  ctag (.clk, .we(fill || flush || inv), .wa(flush ? flush_i : fill_i), .wd((flush || inv) ? 6'd0 : fill_t), .re(1'b1), .ra(ri), .q(tag_q));

	// instruction buffer. The lookup for the next line takes the cache RAM when no other lookup runs (all conditions registered);
	// a line that is not in the cache is not fetched ahead (pf_miss)
	logic cv, nv, pfl, pf_miss;
	logic [17:3] ct, nt; logic [63:0] cl, nl;
	wire in_c = cv && faddr[17:3] == ct;
	wire in_n = nv && faddr[17:3] == nt;
	wire flast = faddr[2:1] == 2'd3;
	wire quiet = !waiting && !ack;
	wire [127:0] both = {cl, nl};
	wire [2:0] fi = {in_n, faddr[2:1]}, fi1 = fi + 3'd1;
	assign hit  = quiet && (in_c || in_n);
	assign hit2 = quiet && ((in_c && (!flast || nv)) || (in_n && !flast));
	assign fdata = {both[127 - 16 * fi -: 16], both[127 - 16 * fi1 -: 16]};
	wire pfgo = cv && !nv && !pf_miss && !pfl && !look && !waiting && !flush;
	assign ri = pfgo ? nt[12:3] : addr[12:3];

	function automatic logic [31:0] pick(input logic [63:0] l, input logic [1:0] i);
		pick = {l[63 - 16 * i -: 16], i == 2'd3 ? 16'd0 : l[63 - 16 * 2'(i + 2'd1) -: 16]};
	endfunction
	task automatic newline(input logic [63:0] l);
		cl <= l; ct <= addr[17:3]; nt <= addr[17:3] + 15'd1; cv <= 1'b1; nv <= 1'b0; pf_miss <= 1'b0;
	endtask

	always_ff @(posedge clk) begin
		ack <= 1'b0; fill <= 1'b0; inv <= 1'b0; m_ack <= 1'b0; look <= 1'b0; pfl <= pfgo;
		if (pfl) begin
			if (tag_q == {1'b1, nt[17:13]}) begin nl <= line_q; nv <= 1'b1; end else pf_miss <= 1'b1;
		end
		if (take && (in_n || (take2 && flast))) begin cl <= nl; ct <= nt; nt <= nt + 15'd1; nv <= 1'b0; pf_miss <= 1'b0; end
		if (!DDRAM_BUSY) begin DDRAM_WE <= 1'b0; DDRAM_RD <= 1'b0; end
		// download
		dl_q <= dl;
		if (dl && !dl_q) begin maxa <= 0; kind <= K_NONE; loaded <= 1'b0; bad <= 1'b0; flush <= 1'b1; flush_i <= 0; cv <= 1'b0; nv <= 1'b0; pfl <= 1'b0; end
		if (flush) begin flush_i <= flush_i + 10'd1; if (flush_i == 10'd1023) flush <= 1'b0; end
		if (dl && ioctl_wr) begin
			kind <= kn; pend <= fits; wd <= ioctl_dout; if (ioctl_addr > maxa) maxa <= ioctl_addr;
			wa <= kn == K_ALL ? ioctl_addr[17:0] : {ioctl_addr[16:0], kn == K_UP};
		end
		if (!dl && dl_q) begin                                       // complete: the next half starts a new pair, as the firmware changes the flash meanwhile
			bad <= maxa != (kind == K_ALL ? 27'h3ffff : 27'h1ffff) || kind == K_NONE;
			if (kind == K_ALL) begin have_lo <= 1'b0; have_up <= 1'b0; loaded <= maxa == 27'h3ffff; end
			else if (kind != K_NONE) begin
				if (maxa == 27'h1ffff && (kind == K_LOW ? have_up : have_lo)) begin loaded <= 1'b1; have_lo <= 1'b0; have_up <= 1'b0; end
				else if (kind == K_LOW) have_lo <= maxa == 27'h1ffff;
				else have_up <= maxa == 27'h1ffff;
			end
		end
		if (!DDRAM_WE && !DDRAM_RD) begin
			if (pend) begin
				pend <= 1'b0; DDRAM_WE <= 1'b1;
				DDRAM_ADDR <= {4'b0011, 8'd0, wa[17:3]}; DDRAM_DIN <= {8{wd}}; DDRAM_BE <= 8'd1 << wa[2:0];
			end else if (!m_wait && req && !waiting && !ack && look && !(tag_q == {1'b1, ra_q[17:13]} && ra_q == addr)) begin
				DDRAM_RD <= 1'b1; DDRAM_ADDR <= {4'b0011, 8'd0, addr[17:3]}; DDRAM_BE <= 8'hff; waiting <= 1'b1;
			end else if (m_req && !m_ack && !m_wait && !waiting && !fill && !flush) begin
				DDRAM_ADDR <= {4'b0011, 8'd0, m_addr}; DDRAM_BE <= m_we ? m_be : 8'hff; DDRAM_DIN <= m_wd;
				if (m_we) begin
					DDRAM_WE <= 1'b1; m_ack <= 1'b1; inv <= 1'b1; fill_i <= m_addr[12:3];
					cv <= 1'b0; nv <= 1'b0; pfl <= 1'b0;
				end else begin DDRAM_RD <= 1'b1; m_wait <= 1'b1; end
			end
		end
		// lookup: the cache RAM gives the line one cycle after the address
		if (req && !ack && !waiting && !pfgo) begin
			look <= 1'b1; ra_q <= addr;
			if (look && ra_q == addr && tag_q == {1'b1, addr[17:13]}) begin
				ack <= 1'b1;
				data <= pick(line_q, addr[2:1]); two <= addr[2:1] != 2'd3;
				if (prog) newline(line_q);
				look <= 1'b0;
			end
		end
		if (m_wait && DDRAM_DOUT_READY) begin m_wait <= 1'b0; m_ack <= 1'b1; m_rd <= DDRAM_DOUT; end
		if (waiting && DDRAM_DOUT_READY) begin
			// DDR3 delivers the bytes of the line in address order from bit 0: byte 0 = DOUT[7:0]
			logic [63:0] be;
			for (int i = 0; i < 8; i++) be[63 - 8 * i -: 8] = DDRAM_DOUT[8 * i +: 8];
			waiting <= 1'b0; fill <= 1'b1; fill_i <= addr[12:3]; fill_d <= be; fill_t <= {1'b1, addr[17:13]};
			ack <= 1'b1; data <= pick(be, addr[2:1]); two <= addr[2:1] != 2'd3;
			if (prog) newline(be);
		end
		if (reset) begin pend <= 1'b0; waiting <= 1'b0; m_wait <= 1'b0; DDRAM_WE <= 1'b0; DDRAM_RD <= 1'b0; loaded <= 1'b0; bad <= 1'b0; have_lo <= 1'b0; have_up <= 1'b0; flush <= 1'b1; flush_i <= 0; cv <= 1'b0; nv <= 1'b0; pfl <= 1'b0; pf_miss <= 1'b0; end
	end
endmodule
