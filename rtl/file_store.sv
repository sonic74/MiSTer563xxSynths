// Files from the OSD: ROM image (index 0 boot.rom, 1) and sound files (index 2), both kept in DDR3
module file_store (
	input  logic        clk, reset,
	input  logic        ioctl_download, ioctl_wr,
	input  logic [15:0] ioctl_index,
	input  logic [26:0] ioctl_addr,
	input  logic [7:0]  ioctl_dout,
	output logic        ioctl_wait,
	output logic        rom_loading, rom_loaded,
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
	always_ff @(posedge clk) begin rom_q <= rom_dl; snd_q <= snd_dl; if (rom_q && !rom_dl) rom_loaded <= 1'b1; end
	initial begin rom_loaded = 1'b0; rom_q = 1'b0; snd_q = 1'b0; end
	assign rom_loading = rom_dl | rom_q;

	logic        pw; logic [19:0] pa; logic [7:0] pd;
	preset_loader loader (.clk, .start(snd_dl && !snd_q), .stop(!snd_dl && snd_q), .wr(ioctl_wr && snd_dl), .data(ioctl_dout),
		.mem_wr(pw), .mem_addr(pa), .mem_data(pd), .count(user_count), .loaded(user_loaded), .failed(user_failed));

	wire  rom_wr = ioctl_wr && rom_dl && (ioctl_addr < 27'h60000);
	logic mem_wait, snd_wr_q;
	always_ff @(posedge clk) snd_wr_q <= ioctl_wr && snd_dl;       // the loader writes one clock later
	assign ioctl_wait = mem_wait | snd_wr_q;
	assign bk_wait = mem_wait | ioctl_download | rom_q | snd_q | pw;
	logic sx_wr;                                                   // registered like bk_wr; both in the same clock: bk_wr first, this one tries again
	always_ff @(posedge clk) sx_wr <= sx_req && !bk_wait;
	assign sx_ack = sx_wr && !bk_wr;
	ddr_rom ddr (.clk, .reset, .dl_wr(rom_wr | pw | bk_wr | sx_ack), .dl_addr(bk_wr ? bk_addr : sx_ack ? sx_addr : pw ? pa : ioctl_addr[19:0]), .dl_data(bk_wr ? bk_data : sx_ack ? sx_data : pw ? pd : ioctl_dout), .dl_wait(mem_wait),
		.req, .addr, .ack, .data,
		.DDRAM_BUSY, .DDRAM_BURSTCNT, .DDRAM_ADDR, .DDRAM_DOUT, .DDRAM_DOUT_READY, .DDRAM_RD, .DDRAM_DIN, .DDRAM_BE, .DDRAM_WE);
endmodule
