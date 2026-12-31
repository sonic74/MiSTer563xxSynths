// Files from the OSD: firmware (index 0 and 1: ROM image, or one of the two .mid files, see mid_rom.sv) and sound files (index 2), all kept in DDR3
module file_store (
	input  logic        clk, reset,
	input  logic        ioctl_download, ioctl_wr,
	input  logic [15:0] ioctl_index,
	input  logic [26:0] ioctl_addr,
	input  logic [7:0]  ioctl_dout,
	output logic        ioctl_wait,
	output logic        rom_loading, rom_loaded,
	output logic        mid_bad, mid_need2,  // .mid files: not usable / the other one is missing
	output logic [10:0] user_count,
	output logic        user_loaded, user_failed,
	input  logic        bk_wr,             // personal sounds, only while !bk_wait
	input  logic [19:0] bk_addr,
	input  logic [7:0]  bk_data,
	output logic        bk_wait,
	input  logic        sx_req,            // sounds received by MIDI: byte write, held until sx_ack
	input  logic [19:0] sx_addr,
	input  logic [7:0]  sx_data,
	output logic        sx_ack,
	input  logic        req,
	input  logic [17:0] addr,
	output logic        ack,
	output logic [23:0] data,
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
	wire is_rom = (ioctl_index[5:0] <= 6'd1), is_snd = (ioctl_index[5:0] == 6'd2);
	wire rom_dl = ioctl_download && is_rom, snd_dl = ioctl_download && is_snd;
	logic rom_q, snd_q;
	always_ff @(posedge clk) begin rom_q <= rom_dl; snd_q <= snd_dl; if ((rom_q && !rom_dl && !mid) || mid_done) rom_loaded <= 1'b1; end
	initial begin rom_loaded = 1'b0; rom_q = 1'b0; snd_q = 1'b0; end
	assign rom_loading = rom_dl | rom_q | mid_q | mid_busy;
	// a file that starts with "M" (MThd) is a .mid file
	logic mid, mid_q, mid_wr_q, mid_done, mid_busy, m_wr, m_req; logic [20:0] m_addr; logic [7:0] m_data; logic [18:0] m_raddr;
	wire  first = ioctl_addr == 27'd0;
	wire  mid_now = first ? ioctl_dout == 8'h4d : mid;
	always_ff @(posedge clk) begin
		if (ioctl_wr && rom_dl && first) mid <= ioctl_dout == 8'h4d;
		mid_q <= !rom_dl && rom_q; mid_wr_q <= ioctl_wr && rom_dl;
	end
	initial mid = 1'b0;
	mid_rom mid_rom (.clk, .reset, .start(ioctl_wr && rom_dl && first && ioctl_dout == 8'h4d), .stop(!rom_dl && rom_q && mid), .wr(ioctl_wr && rom_dl && mid && !first), .data(ioctl_dout),
		.mem_wr(m_wr), .mem_addr(m_addr), .mem_data(m_data), .mem_wait, .rd_req(m_req), .rd_addr(m_raddr), .rd_ack(ack && mid_busy), .rd_data(data),
		.busy(mid_busy), .done(mid_done), .bad(mid_bad), .need2(mid_need2));

	logic        pw; logic [19:0] pa; logic [7:0] pd;
	preset_loader loader (.clk, .start(snd_dl && !snd_q), .stop(!snd_dl && snd_q), .wr(ioctl_wr && snd_dl), .data(ioctl_dout),
		.mem_wr(pw), .mem_addr(pa), .mem_data(pd), .count(user_count), .loaded(user_loaded), .failed(user_failed));

	wire  rom_wr = ioctl_wr && rom_dl && (ioctl_addr < 27'h60000) && !mid_now;
	logic mem_wait, snd_wr_q;
	always_ff @(posedge clk) snd_wr_q <= ioctl_wr && snd_dl;       // the loader writes one clock later
	assign ioctl_wait = mem_wait | snd_wr_q | mid_wr_q | mid_q | mid_busy;
	assign bk_wait = mem_wait | ioctl_download | rom_q | snd_q | pw | mid_q | mid_busy;
	logic sx_wr;                                                   // registered like bk_wr; both in the same clock: bk_wr first, this one tries again
	always_ff @(posedge clk) sx_wr <= sx_req && !bk_wait;
	assign sx_ack = sx_wr && !bk_wr;
	ddr_rom ddr (.clk, .reset, .dl_wr(rom_wr | pw | bk_wr | sx_ack | m_wr), .dl_addr(m_wr ? m_addr : {1'b0, bk_wr ? bk_addr : sx_ack ? sx_addr : pw ? pa : ioctl_addr[19:0]}), .dl_data(m_wr ? m_data : bk_wr ? bk_data : sx_ack ? sx_data : pw ? pd : ioctl_dout), .dl_wait(mem_wait),
		.req(mid_busy ? m_req : req), .addr(mid_busy ? m_raddr : {1'b0, addr}), .ack, .data,
		.DDRAM_BUSY, .DDRAM_BURSTCNT, .DDRAM_ADDR, .DDRAM_DOUT, .DDRAM_DOUT_READY, .DDRAM_RD, .DDRAM_DIN, .DDRAM_BE, .DDRAM_WE);
endmodule
