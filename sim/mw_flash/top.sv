module top (
	input  logic clk, reset, rom_loaded, output logic hold,
	input  logic req, prog, input logic [17:1] addr, output logic ack, two, output logic [31:0] data, output logic hit, output logic [31:0] fdata, input logic take,
	input  logic w_req, w_word, input logic [17:1] w_addr, input logic [15:0] w_data, output logic w_ack,
	input  logic DDRAM_BUSY, DDRAM_DOUT_READY, input logic [63:0] DDRAM_DOUT, output logic [28:0] DDRAM_ADDR, output logic DDRAM_RD, DDRAM_WE, output logic [63:0] DDRAM_DIN, output logic [7:0] DDRAM_BE,
	input  logic img_mounted, img_readonly, input logic [63:0] img_size, output logic [31:0] sd_lba, output logic sd_rd, sd_wr, input logic sd_ack,
	input  logic [8:0] sd_buff_addr, input logic [7:0] sd_buff_dout, output logic [7:0] sd_buff_din, input logic sd_buff_wr, output logic [5:0] ev, output logic pending);
	logic m_req, m_we, m_ack; logic [17:3] m_addr; logic [7:0] m_be; logic [63:0] m_wd, m_rd;
	mw_rom rom (.clk, .reset, .ioctl_download(1'b0), .ioctl_wr(1'b0), .ioctl_index(16'd0), .ioctl_addr(27'd0), .ioctl_dout(8'd0), .ioctl_wait(), .loading(), .loaded(), .bad(),
		.req, .addr, .prog, .ack, .data, .two, .faddr(addr), .hit, .hit2(), .fdata, .take, .take2(1'b0),
		.m_req, .m_we, .m_addr, .m_be, .m_wd, .m_rd, .m_ack, .DDRAM_BUSY, .DDRAM_BURSTCNT(), .DDRAM_ADDR, .DDRAM_DOUT, .DDRAM_DOUT_READY, .DDRAM_RD, .DDRAM_DIN, .DDRAM_BE, .DDRAM_WE);
	mw_flash #(.CLK_HZ(400_000)) dut (.clk, .reset, .rom_loaded, .hold, .w_req, .w_word, .w_addr, .w_data, .w_ack, .m_req, .m_we, .m_addr, .m_be, .m_wd, .m_rd, .m_ack,
		.img_mounted, .img_readonly, .img_size, .sd_lba, .sd_rd, .sd_wr, .sd_ack, .sd_buff_addr, .sd_buff_dout, .sd_buff_din, .sd_buff_wr,
		.ev_loaded(ev[0]), .ev_new(ev[1]), .ev_saved(ev[2]), .ev_bad(ev[3]), .ev_nofile(ev[4]), .ev_error(ev[5]), .pending);
endmodule
