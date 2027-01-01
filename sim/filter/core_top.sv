// Virus core with the filter curve, for sim/run_filter_core.sh
module core_top (input logic clk, rst, output logic rom_req, output logic [17:0] rom_addr, input logic rom_ack, input logic [23:0] rom_data, input logic midi_rx, demo_req, input logic frame_end,
	output logic audio_strobe, running, shown);
	logic t_sx, t_sy, t_rd; logic [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra;
	virus_core core (.clk, .rst, .rom_req, .rom_addr, .rom_ack, .rom_data, .midi_rx, .midi_rx2(1'b1), .midi_channel(5'd0), .step_valid(1'b0), .step(8'd0), .bank_next(1'b0), .user_count(11'd0), .user_loaded(1'b0),
		.midi_out(1'b0), .send_req(1'b0), .eb_q(8'd0), .knob_mode(2'd0), .save_req(1'b0), .demo_req, .multi_mode(1'b0), .mb_q(8'd0), .mbank_busy(1'b0), .bank_busy(1'b0), .sx_ack(1'b0), .edit_part(5'd0),
		.running, .audio_strobe, .t_sx, .t_sy, .t_rd, .t_xa, .t_xd, .t_ya, .t_yd, .t_xq, .t_ra);
	filter_view fv (.clk, .ce_pix(1'b0), .multi(1'b0), .t_sx, .t_sy, .t_rd, .t_xa, .t_xd, .t_ya, .t_yd, .t_xq, .t_ra, .h(10'd0), .v(10'd0), .frame_end, .shown, .on(), .rgb());
endmodule
