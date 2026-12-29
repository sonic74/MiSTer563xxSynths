// Microwave firmware image (256 KB, the two EPROM halves interleaved) in DDR3 at $30000000, read by the CPU as 16 bit words
// through a direct mapped cache of 1024 lines of 8 bytes. Download: bytes from the OSD (index 0 = boot.rom, 1 = "Load firmware").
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
	output logic        bad,              // a file of the wrong size

	input  logic        req,              // held until ack
	input  logic [17:1] addr,
	output logic        ack,
	output logic [15:0] data,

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
	wire dl = ioctl_download && (ioctl_index[7:0] == 8'd0 || ioctl_index[7:0] == 8'd1);
	logic dl_q, pend, waiting;
	logic [17:0] wa, maxa; logic [7:0] wd;
	assign ioctl_wait = pend | (dl && ioctl_wr);
	assign loading = dl;

	// cache: line = 64 bits, tag = address bits 17:13 + valid
	logic [63:0] line_q; logic [5:0] tag_q;
	logic        fill; logic [9:0] fill_i; logic [63:0] fill_d; logic [5:0] fill_t;
	logic [9:0] ri; logic [17:1] ra_q; logic look;
	logic flush; logic [9:0] flush_i;
	ram_sdp #(.AW(10), .DW(64)) cdat (.clk, .we(fill), .wa(fill_i), .wd(fill_d), .re(1'b1), .ra(ri), .q(line_q));
	ram_sdp #(.AW(10), .DW(6))  ctag (.clk, .we(fill || flush), .wa(flush ? flush_i : fill_i), .wd(flush ? 6'd0 : fill_t), .re(1'b1), .ra(ri), .q(tag_q));
	assign ri = addr[12:3];

	always_ff @(posedge clk) begin
		ack <= 1'b0; fill <= 1'b0; look <= 1'b0;
		if (!DDRAM_BUSY) begin DDRAM_WE <= 1'b0; DDRAM_RD <= 1'b0; end
		// download
		dl_q <= dl;
		if (dl && !dl_q) begin maxa <= 0; loaded <= 1'b0; bad <= 1'b0; flush <= 1'b1; flush_i <= 0; end
		if (flush) begin flush_i <= flush_i + 10'd1; if (flush_i == 10'd1023) flush <= 1'b0; end
		if (dl && ioctl_wr) begin pend <= 1'b1; wa <= ioctl_addr[17:0]; wd <= ioctl_dout; if (ioctl_addr[17:0] > maxa) maxa <= ioctl_addr[17:0]; end
		if (!dl && dl_q) begin loaded <= (maxa == 18'h3ffff); bad <= (maxa != 18'h3ffff); end
		if (!DDRAM_WE && !DDRAM_RD) begin
			if (pend) begin
				pend <= 1'b0; DDRAM_WE <= 1'b1;
				DDRAM_ADDR <= {4'b0011, 8'd0, wa[17:3]}; DDRAM_DIN <= {8{wd}}; DDRAM_BE <= 8'd1 << wa[2:0];
			end else if (req && !waiting && !ack && look && !(tag_q == {1'b1, ra_q[17:13]} && ra_q == addr)) begin
				DDRAM_RD <= 1'b1; DDRAM_ADDR <= {4'b0011, 8'd0, addr[17:3]}; DDRAM_BE <= 8'hff; waiting <= 1'b1;
			end
		end
		// lookup: the cache RAM gives the line one cycle after the address
		if (req && !ack && !waiting) begin
			look <= 1'b1; ra_q <= addr;
			if (look && ra_q == addr && tag_q == {1'b1, addr[17:13]}) begin
				ack <= 1'b1;
				data <= line_q[63 - 16 * addr[2:1] -: 16];
				look <= 1'b0;
			end
		end
		if (waiting && DDRAM_DOUT_READY) begin
			// DDR3 delivers the bytes of the line in address order from bit 0: byte 0 = DOUT[7:0]
			logic [63:0] be;
			for (int i = 0; i < 8; i++) be[63 - 8 * i -: 8] = DDRAM_DOUT[8 * i +: 8];
			waiting <= 1'b0; fill <= 1'b1; fill_i <= addr[12:3]; fill_d <= be; fill_t <= {1'b1, addr[17:13]};
			ack <= 1'b1; data <= be[63 - 16 * addr[2:1] -: 16];
		end
		if (reset) begin pend <= 1'b0; waiting <= 1'b0; DDRAM_WE <= 1'b0; DDRAM_RD <= 1'b0; loaded <= 1'b0; bad <= 1'b0; flush <= 1'b1; flush_i <= 0; end
	end
endmodule
