// whole Microwave core with its MIDI path, for sim/mw_sys
module top (
	input  logic        clk, rst,
	output logic        rom_req, input logic rom_ack, output logic [17:1] rom_addr, input logic [15:0] rom_data,
	input  logic        u_valid, input logic [7:0] u_data,          // MIDI bytes from the "UART"
	output logic        mo_valid, output logic [7:0] mo_data,       // MIDI out
	output logic        fw_valid, output logic [7:0] fw_data,       // what the firmware gets
	input  logic        single, multi, step_valid, input logic [7:0] step, input logic [1:0] knob_mode,
	input  logic [6:0]  lcd_ra, output logic [7:0] lcd_rd, output logic lcd_changed,
	output logic [95:0] audio4, output logic audio_strobe,
	output logic        dbg_insn, output logic [31:0] dbg_pc, output logic dbg_bad, output logic dbg_dsp_unimpl
);
	logic tx_valid; logic [7:0] tx_data;
	logic [7:0] enc [8];
	assign enc = '{8{8'd0}};
	mw_midi midi (.clk, .rst, .in_valid(u_valid), .in_data(u_data), .fw_valid, .fw_data, .fw_tx_valid(tx_valid), .fw_tx_data(tx_data),
		.out_valid(mo_valid), .out_data(mo_data), .step_valid, .step, .bank_next(1'b0), .single, .multi, .channel(4'd0), .knob_mode);
	mw_core core (.clk, .rst, .rom_req, .rom_addr, .rom_ack, .rom_data, .midi_rx_valid(fw_valid), .midi_rx_data(fw_data),
		.midi_tx_valid(tx_valid), .midi_tx_data(tx_data), .buttons(7'd0), .enc, .enc_taken(), .lcd_ra, .lcd_rd, .leds(), .lcd_changed,
		.audio4, .audio_strobe, .dbg_insn, .dbg_pc, .dbg_bad, .dbg_dsp_unimpl);
endmodule
