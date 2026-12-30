// Sound selection of the Microwave core: prog_no steps (gamepad, keyboard, OSD) and the bank select become MIDI messages
// (bank select CC 32 = bank, prog_no change) on the chosen channel; OSD single / multi mode sends a mode dump.
module mw_prog (
	input  logic        clk, rst,
	input  logic        step_valid,
	input  logic [7:0]  step,                 // signed
	input  logic        bank_next,
	input  logic        single, multi,        // one clock pulses
	input  logic [3:0]  channel,              // 0 = channel 1
	output logic [6:0]  prog_no,
	output logic        bank,
	output logic        msg_req,
	output logic [3:0]  msg_len,
	output logic [63:0] msg,
	input  logic        msg_ack
);
	always_ff @(posedge clk) begin
		if (msg_ack) msg_req <= 1'b0;
		if (step_valid || bank_next) begin
			logic [8:0] p;
			logic b;
			p = {2'b00, prog_no} + {{1{step[7]}}, step};
			b = bank ^ bank_next;
			// past the end of a bank: on into the other one
			if (step_valid && p[8]) begin p = p + 9'd128; b = !b; end
			else if (step_valid && p[7]) begin p = p - 9'd128; b = !b; end
			prog_no <= p[6:0]; bank <= b;
			msg_req <= 1'b1; msg_len <= 4'd5;
			msg <= {4'hb, channel, 8'h20, 7'd0, b, 4'hc, channel, 1'b0, p[6:0], 24'd0};
		end
		if (single || multi) begin
			msg_req <= 1'b1; msg_len <= 4'd7;
			msg <= {8'hf0, 8'h3e, 8'h0e, 8'h00, 8'h17, 7'd0, multi, 8'hf7, 8'd0};
		end
		if (rst) begin prog_no <= 7'd0; bank <= 1'b0; msg_req <= 1'b0; end
	end
endmodule
