// Complete Virus A sound engine: DSP + host controller + MIDI receiver
module virus_core #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk, rst,
	output logic        rom_req,
	output logic [17:0] rom_addr,
	input  logic        rom_ack,
	input  logic [23:0] rom_data,
	output logic        sx_req,              // sounds received by MIDI, to file_store
	output logic [19:0] sx_addr,
	output logic [7:0]  sx_data,
	input  logic        sx_ack,
	input  logic        midi_rx, midi_rx2,   // two inputs: USB (Linux) and user port
	input  logic [4:0]  midi_channel,
	input  logic        step_valid,
	input  logic [7:0]  step,
	input  logic        bank_next,
	input  logic [10:0] user_count,
	input  logic        user_loaded,
	output logic        eb_wr,
	output logic [7:0]  eb_addr, eb_data,
	output logic [7:0]  eb_raddr,
	input  logic        midi_out, send_req,
	output logic        midi_tx,
	input  logic [7:0]  eb_q,
	input  logic [1:0]  knob_mode,
	input  logic        save_req,
	input  logic        demo_req,
	output logic        demo,
	input  logic        multi_mode,
	output logic        multi,
	output logic [7:0]  multi_no,        // from 128: personal multis
	// personal multis: a second sound_bank with its own edit buffer (mb)
	output logic        mb_wr,
	output logic [7:0]  mb_addr, mb_data,
	output logic [7:0]  mb_raddr,
	input  logic [7:0]  mb_q,
	output logic        msave, msave_new,
	output logic [6:0]  msave_slot,
	input  logic        mbank_busy, msave_copied, msave_done, msave_done_new,
	input  logic [2:0]  msave_result,
	input  logic [6:0]  msaved_slot,
	input  logic [15:0] msave_digits,
	input  logic [7:0]  mmy_count,
	output logic        medited,
	// editing: the program buttons change a value of this part
	input  logic [4:0]  edit_part,       // 0 = off, 1-16
	input  logic [2:0]  edit_val,        // 0 sound, 1 volume, 2 MIDI channel, 3 low key, 4 high key, 5 transpose, 6 detune, 7 on/off
	output logic        ed_on,
	output logic [10:0] ed_no,           // sound of the part
	output logic [79:0] ed_name,
	output logic [6:0]  ed_cur,
	output logic        save, save_new,
	output logic [6:0]  save_slot,
	input  logic        bank_busy, save_copied, save_done, save_done_new,
	input  logic [2:0]  save_result,
	input  logic [6:0]  saved_slot,
	input  logic [15:0] save_digits,
	input  logic [7:0]  my_count,
	output logic [10:0] program_no,
	output logic        edited,
	output logic [79:0] program_name,
	output logic [7:0]  program_ver,
	output logic        cc_valid,
	output logic [6:0]  cc_num, cc_val,
	output logic        running, rom_bad, midi_activity,
	output logic [23:0] audio_l, audio_r,
	output logic        audio_strobe,
	output logic        t_sx, t_sy, t_rd,                      // stores and loads of the DSP for filter_view
	output logic [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra
);
	logic [7:0]  md; logic mv;
	logic [7:0]  ud [2]; logic [1:0] uv;
	uart_rx #(.CLK_HZ(CLK_HZ)) uart (.clk, .rst, .rx(midi_rx), .data(ud[0]), .valid(uv[0]));
	uart_rx #(.CLK_HZ(CLK_HZ)) uart2 (.clk, .rst, .rx(midi_rx2), .data(ud[1]), .valid(uv[1]));
	midi_merge2 #(.CLK_HZ(CLK_HZ)) midi_in (.clk, .rst, .in_valid(uv), .in_data(ud), .out_valid(mv), .out_data(md));
	assign midi_activity = mv && md < 8'hf8;         // not clock and active sensing

	logic        dsp_rst, h_we, rx_wr, rx_full, tx_rd, tx_empty;
	logic [23:0] pc0, h_addr, h_wdata, tx_data;
	logic [24:0] rx_data;
	virus_host #(.CLK_HZ(CLK_HZ)) host (
		.clk, .rst, .rom_req, .rom_addr, .rom_ack, .rom_data, .sx_req, .sx_addr, .sx_data, .sx_ack,
		.dsp_rst, .dsp_reset_pc(pc0), .h_we, .h_addr, .h_wdata, .rx_wr, .rx_data, .rx_full, .tx_rd, .tx_data, .tx_empty, .frame(audio_strobe),
		.midi_data(md), .midi_valid(mv), .midi_channel, .step_valid, .step, .bank_next, .user_count, .user_loaded, .eb_wr, .eb_addr, .eb_data, .eb_raddr, .midi_out, .send_req, .midi_tx, .eb_q, .knob_mode, .save_req, .demo_req, .demo, .multi_mode, .multi, .multi_no, .mb_wr, .mb_addr, .mb_data, .mb_raddr, .mb_q, .msave, .msave_new, .msave_slot, .mbank_busy, .msave_copied, .msave_done, .msave_done_new, .msave_result, .msaved_slot, .msave_digits, .mmy_count, .medited, .edit_part, .edit_val, .ed_on, .ed_no, .ed_name, .ed_cur, .save, .save_new, .save_slot, .bank_busy, .save_copied, .save_done, .save_done_new, .save_result, .saved_slot, .save_digits, .my_count, .program_no, .edited, .program_name, .program_ver, .cc_valid, .cc_num, .cc_val, .running, .rom_bad
	);
	dsp56303 #(.CLK_HZ(CLK_HZ)) dsp (
		.clk, .rst(dsp_rst), .reset_pc(pc0), .h_we, .h_space(2'd0), .h_addr, .h_wdata,
		.host_rx_wr(rx_wr), .host_rx_data(rx_data), .host_rx_full(rx_full), .host_rx_count(), .host_tx_rd(tx_rd), .host_tx_data(tx_data),
		.host_tx_empty(tx_empty), .host_flags_out(), .audio_l, .audio_r, .audio_strobe, .t_sx, .t_sy, .t_rd, .t_xa, .t_xd, .t_ya, .t_yd, .t_xq, .t_ra,
		.dbg_retire(), .dbg_retire_pc(), .dbg_unimpl(), .dbg_ce()
	);
endmodule
