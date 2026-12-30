// whole Microwave core with its MIDI path, for sim/mw_sys
module top (
	input  logic        clk, rst,
	// DDR3 with the firmware image (the real ROM path of the core: mw_rom with its cache)
	input  logic        DDRAM_BUSY, output logic [28:0] DDRAM_ADDR, input logic [63:0] DDRAM_DOUT, input logic DDRAM_DOUT_READY, output logic DDRAM_RD,
	input  logic        u_valid, input logic [7:0] u_data,          // MIDI bytes from the "UART"
	output logic        mo_valid, output logic [7:0] mo_data,       // MIDI out
	output logic        fw_valid, output logic [7:0] fw_data,       // what the firmware gets
	input  logic        single, multi, step_valid, input logic [7:0] step, input logic [1:0] knob_mode,
	input  logic [6:0]  lcd_ra, output logic [7:0] lcd_rd, output logic lcd_changed,
	output logic [95:0] audio4, output logic audio_strobe,
	output logic        dbg_insn, output logic [31:0] dbg_pc, output logic dbg_bad, output logic dbg_dsp_unimpl
);
	logic tx_valid; logic [7:0] tx_data;
	logic rom_req, rom_ack; logic [17:1] rom_addr; logic [31:0] rom_data;
	logic rom_two, rom_prog, rom_hit, rom_hit2, rom_take, rom_take2; logic [17:1] rom_faddr; logic [31:0] rom_fdata;
	mw_rom rom (.clk, .reset(rst), .ioctl_download(1'b0), .ioctl_wr(1'b0), .ioctl_index(16'd0), .ioctl_addr(27'd0), .ioctl_dout(8'd0), .ioctl_wait(),
		.loading(), .loaded(), .bad(), .req(rom_req), .addr(rom_addr), .ack(rom_ack), .data(rom_data),
		.prog(rom_prog), .two(rom_two), .faddr(rom_faddr), .hit(rom_hit), .hit2(rom_hit2), .fdata(rom_fdata), .take(rom_take), .take2(rom_take2),
		.DDRAM_BUSY, .DDRAM_BURSTCNT(), .DDRAM_ADDR, .DDRAM_DOUT, .DDRAM_DOUT_READY, .DDRAM_RD, .DDRAM_DIN(), .DDRAM_BE(), .DDRAM_WE());
	logic [7:0] enc [8];
	assign enc = '{8{8'd0}};
	mw_midi midi (.clk, .rst, .in_valid(u_valid), .in_data(u_data), .fw_valid, .fw_data, .fw_tx_valid(tx_valid), .fw_tx_data(tx_data),
		.out_valid(mo_valid), .out_data(mo_data), .step_valid, .step, .bank_next(1'b0), .single, .multi, .channel(4'd0), .knob_mode);
	mw_core core (.clk, .rst, .rom_req, .rom_addr, .rom_ack, .rom_two, .rom_prog, .rom_faddr, .rom_hit, .rom_hit2, .rom_fdata, .rom_take, .rom_take2, .rom_data, .midi_rx_valid(fw_valid), .midi_rx_data(fw_data),
		.midi_tx_valid(tx_valid), .midi_tx_data(tx_data), .buttons(7'd0), .enc, .enc_taken(), .lcd_ra, .lcd_rd, .leds(), .lcd_changed,
		.audio4, .audio_strobe, .dbg_insn, .dbg_pc, .dbg_bad, .dbg_dsp_unimpl);
endmodule
