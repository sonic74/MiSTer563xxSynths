// whole Microwave core with its MIDI path, for sim/mw_sys
module top (
	input  logic        clk, rst,
	// DDR3 with the firmware image (the real ROM path of the core: mw_rom with its cache)
	input  logic        DDRAM_BUSY, output logic [28:0] DDRAM_ADDR, input logic [63:0] DDRAM_DOUT, input logic DDRAM_DOUT_READY, output logic DDRAM_RD, DDRAM_WE, output logic [7:0] DDRAM_BURSTCNT, output logic [63:0] DDRAM_DIN, output logic [7:0] DDRAM_BE,
	// sound file and saving
	input  logic        rom_loaded, save, demo, output logic demo_on, input logic img_mounted, input logic [63:0] img_size, output logic [31:0] sd_lba, output logic sd_rd, sd_wr, input logic sd_ack,
	input  logic [8:0]  sd_buff_addr, input logic [7:0] sd_buff_dout, output logic [7:0] sd_buff_din, input logic sd_buff_wr, output logic [8:0] ev, output logic hold, pending,
	input  logic        u_valid, input logic [7:0] u_data,          // MIDI bytes from the "UART"
	output logic        mo_valid, output logic [7:0] mo_data,       // MIDI out
	output logic        fw_valid, output logic [7:0] fw_data,       // what the firmware gets
	input  logic        multi_mode, single, multi, step_valid, input logic [7:0] step, input logic [1:0] knob_mode, input logic [10:0] ps2_key,
	input  logic [6:0]  lcd_ra, output logic [7:0] lcd_rd, output logic lcd_changed,
	output logic [95:0] audio4, output logic audio_strobe,
	output logic        dbg_insn, output logic [31:0] dbg_pc, output logic dbg_bad, output logic dbg_dsp_unimpl
);
	logic tx_valid; logic [7:0] tx_data;
	logic rom_req, rom_ack; logic [17:1] rom_addr; logic [31:0] rom_data;
	logic rom_two, rom_prog, rom_hit, rom_hit2, rom_take, rom_take2; logic [17:1] rom_faddr; logic [31:0] rom_fdata;
	logic flw_req, flw_word, flw_ack, m_req, m_we, m_ack; logic [15:0] flw_data; logic [17:3] m_addr; logic [7:0] m_be; logic [63:0] m_wd, m_rd; logic [55:0] lcd_loc;
	wire srst = rst || hold;
	logic ra_rd, ra_we, ra_busy, ra_valid, fx_rd, fx_we, fx_busy, fx_valid; logic [28:0] ra_addr; logic [63:0] ra_din, fx_din; logic [7:0] ra_be, fx_be; logic [16:1] fx_addr;
	mw_ddr_mux mux (
	.clk(clk), .a_rd(ra_rd), .a_we(ra_we), .a_addr(ra_addr), .a_din(ra_din), .a_be(ra_be), .a_busy(ra_busy), .a_valid(ra_valid),
	.b_rd(fx_rd), .b_we(fx_we), .b_addr({4'b0011, 7'd0, 2'b10, fx_addr}), .b_din(fx_din), .b_be(fx_be), .b_busy(fx_busy), .b_valid(fx_valid),
		.DDRAM_BUSY, .DDRAM_BURSTCNT, .DDRAM_ADDR, .DDRAM_DOUT_READY, .DDRAM_RD, .DDRAM_DIN, .DDRAM_BE, .DDRAM_WE);
	mw_rom rom (.clk, .reset(rst), .ioctl_download(1'b0), .ioctl_wr(1'b0), .ioctl_index(16'd0), .ioctl_addr(27'd0), .ioctl_dout(8'd0), .ioctl_wait(),
		.loading(), .loaded(), .bad(), .req(rom_req), .addr(rom_addr), .ack(rom_ack), .data(rom_data),
		.prog(rom_prog), .two(rom_two), .faddr(rom_faddr), .hit(rom_hit), .hit2(rom_hit2), .fdata(rom_fdata), .take(rom_take), .take2(rom_take2),
		.DDRAM_BUSY(ra_busy), .DDRAM_BURSTCNT(), .DDRAM_ADDR(ra_addr), .DDRAM_DOUT, .DDRAM_DOUT_READY(ra_valid), .DDRAM_RD(ra_rd), .DDRAM_DIN(ra_din), .DDRAM_BE(ra_be), .DDRAM_WE(ra_we), .m_req, .m_we, .m_addr, .m_be, .m_wd, .m_rd, .m_ack);
	mw_flash flash (.clk, .reset(rst), .rom_loaded, .hold, .w_req(flw_req), .w_word(flw_word), .w_addr(rom_addr), .w_data(flw_data), .w_ack(flw_ack),
		.m_req, .m_we, .m_addr, .m_be, .m_wd, .m_rd, .m_ack, .img_mounted, .img_readonly(1'b0), .img_size, .sd_lba, .sd_rd, .sd_wr, .sd_ack, .sd_buff_addr, .sd_buff_dout, .sd_buff_din, .sd_buff_wr,
		.ev_loaded(ev[0]), .ev_new(ev[1]), .ev_saved(ev[2]), .ev_bad(ev[3]), .ev_nofile(ev[4]), .ev_error(ev[5]), .pending);
	logic [7:0] enc [8];
	logic [31:0] lcd_demo; logic [6:0] btn; logic [7:0] dial, enc_taken; logic d_single, d_multi, d_prog;
	logic [31:0] leds_w /* verilator public_flat_rd */, leds_q = 0;
	always_ff @(posedge clk) begin leds_q <= 32'(leds_w); if (leds_q != 32'(leds_w)) $display("LEDS %08x at %0d ms", 32'(leds_w), ms); if (srst) begin msc <= 0; ms <= 0; end else if (msc == 71999) begin msc <= 0; ms <= ms + 1; end else msc <= msc + 1; end
	int msc = 0, ms = 0;
	logic [39:0] title; logic [9:0] pb; logic [7:0] pe [4]; logic pp, tv; logic [7:0] tn;
	mw_panel panel (.clk, .off(srst | demo_on), .ps2_key, .buttons(pb), .enc(pe), .enc_taken(enc_taken[3:0]), .step_valid, .step, .multi_mode, .title, .prog_valid(pp), .turn_valid(tv), .turn(tn));
	assign enc = '{pe[0], pe[1], pe[2], pe[3], dial, 8'd0, 8'd0, 8'd0};
	mw_demo dem (.clk, .rst(srst), .ready(1'b1), .toggle(demo), .other(step_valid), .multi_mode, .turn_valid(tv), .turn(tn), .lcd(lcd_demo), .on(demo_on), .buttons(btn), .dial, .dial_taken(enc_taken[4]), .single(d_single), .multi(d_multi), .prog(d_prog));
	mw_midi midi (.clk, .rst(srst), .save, .multi_mode, .lcd_loc, .ev_multi(ev[6]), .ev_fail(ev[7]), .ev_sent(ev[8]), .in_valid(u_valid), .in_data(u_data), .fw_valid, .fw_data, .fw_tx_valid(tx_valid), .fw_tx_data(tx_data),
		.out_valid(mo_valid), .out_data(mo_data), .step_valid(pp | d_prog), .step(pp ? step : 8'd0), .bank_next(1'b0), .single(single | d_single), .multi(multi | d_multi), .channel(4'd0), .knob_mode);
	mw_core core (.clk, .rst(srst), .flw_req, .flw_word, .flw_data, .flw_ack, .lcd_loc, .rom_req, .rom_addr, .rom_ack, .rom_two, .rom_prog, .rom_faddr, .rom_hit, .rom_hit2, .rom_fdata, .rom_take, .rom_take2, .rom_data, .midi_rx_valid(fw_valid), .midi_rx_data(fw_data),
		.midi_tx_valid(tx_valid), .midi_tx_data(tx_data), .buttons({3'd0, btn} | pb), .enc, .enc_taken, .lcd_title(title), .lcd_demo, .lcd_ra, .lcd_rd, .leds(leds_w), .lcd_changed,
		.fx_busy, .fx_rd, .fx_we, .fx_addr, .fx_din, .fx_be, .fx_dout(DDRAM_DOUT), .fx_valid,
		.audio4, .audio_strobe, .dbg_insn, .dbg_pc, .dbg_bad, .dbg_dsp_unimpl);
endmodule
