// MIDI path of the Microwave core: UART bytes -> knob modes -> merger (+ own messages: sound selection, mode, edit buffer request) -> firmware;
// firmware output -> (requested dumps taken out) -> UART. "Save sound": mw_save.sv.
module mw_midi #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk, rst,
	input  logic        in_valid,             // bytes from the UART
	input  logic [7:0]  in_data,
	output logic        fw_valid,             // to the firmware (SCI)
	output logic [7:0]  fw_data,
	input  logic        fw_tx_valid,          // from the firmware
	input  logic [7:0]  fw_tx_data,
	output logic        out_valid,            // to the UART
	output logic [7:0]  out_data,
	// sound selection
	input  logic        step_valid,
	input  logic [7:0]  step,
	input  logic        bank_next,
	input  logic        single, multi,
	input  logic [3:0]  channel,
	input  logic [1:0]  knob_mode,
	// save the sound
	input  logic        save, multi_mode,
	input  logic [55:0] lcd_loc,
	output logic        ev_multi, ev_fail, ev_sent
);
	logic        dump_now, cap_valid, cap_done, lg_req, lg_last, lg_next; logic [8:0] cap_i; logic [7:0] cap_data, lg_data;
	logic        k_valid; logic [7:0] k_data;
	logic        p_req, p_ack, k_req, k_ack, m_ack;
	logic [3:0]  p_len; logic [63:0] p_msg;
	mw_prog prog (.clk, .rst, .step_valid, .step, .bank_next, .single, .multi, .channel, .prog_no(), .bank(),
		.msg_req(p_req), .msg_len(p_len), .msg(p_msg), .msg_ack(p_ack));
	mw_knobs knobs (.clk, .rst, .mode(knob_mode), .channel, .in_valid, .in_data, .out_valid(k_valid), .out_data(k_data),
		.fw_valid, .fw_data, .tx_in_valid(fw_tx_valid), .tx_in_data(fw_tx_data), .tx_valid(out_valid), .tx_data(out_data),
		.req(k_req), .req_ack(k_ack), .dump_now, .cap_valid, .cap_done, .cap_i, .cap_data);
	mw_save #(.CLK_HZ(CLK_HZ)) saver (.clk, .rst, .start(save), .multi(multi_mode), .dump_now, .cap_valid, .cap_done, .cap_i, .cap_data, .lcd_loc,
		.fw_valid, .fw_data, .lg_req, .lg_data, .lg_last, .lg_next, .ev_multi, .ev_fail, .ev_sent);
	// own messages: sound selection first, then the edit buffer request
	wire        sel_p = p_req;
	assign p_ack = m_ack && sel_p;
	assign k_ack = m_ack && !sel_p;
	mw_midi_merge #(.CLK_HZ(CLK_HZ)) merge (.clk, .rst, .in_valid(k_valid), .in_data(k_data),
		.msg_req(p_req || k_req), .msg_len(sel_p ? p_len : 4'd8), .msg(sel_p ? p_msg : 64'hf0_3e_0e_00_00_20_00_f7), .msg_ack(m_ack), .lg_req, .lg_data, .lg_last, .lg_next,
		.out_valid(fw_valid), .out_data(fw_data));
endmodule
