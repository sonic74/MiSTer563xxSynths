// MIDI into the Microwave: the bytes from the UART, and messages of the core itself (program selection, mode switch) put in between
// whole messages. Bytes go to the SCI no faster than MIDI (one per 320 us), so the firmware never loses one. If a message of the core
// came between, the running status of the UART stream is sent again.
module mw_midi_merge #(parameter int CLK_HZ = 72_000_000) (
	input  logic       clk, rst,
	input  logic       in_valid,               // from the UART
	input  logic [7:0] in_data,
	// own message: up to 8 bytes, taken when msg_ack
	input  logic       msg_req,
	input  logic [3:0] msg_len,
	input  logic [63:0] msg,                   // first byte in bits 63:56
	output logic       msg_ack,
	// long message (a sound dump): bytes one by one, lg_data is the current one, lg_next takes it
	input  logic       lg_req,
	input  logic [7:0] lg_data,
	input  logic       lg_last,
	output logic       lg_next,
	output logic       out_valid,
	output logic [7:0] out_data
);
	localparam int GAP = CLK_HZ / 3125;        // 320 us
	// UART bytes wait in a small FIFO
	logic [7:0] q [256]; logic [7:0] wp, rp; logic [8:0] n;       // as long as a sound dump takes
	logic       lg;                            // long message being sent
	logic [15:0] t;                            // clocks since the last byte out
	logic [7:0] rs;                            // running status of the UART stream
	logic [1:0] need;                          // data bytes still missing in the UART message
	logic       sx;                            // inside a SysEx of the UART stream
	logic       resend;                        // own message went out: send rs again before UART data
	logic [63:0] m; logic [3:0] ml;            // own message being sent
	logic       pop;
	function automatic logic [1:0] dlen(input logic [7:0] s);
		dlen = (s[7:4] == 4'hc || s[7:4] == 4'hd) ? 2'd1 : (s[7:4] == 4'hf) ? ((s == 8'hf1 || s == 8'hf3) ? 2'd1 : (s == 8'hf2) ? 2'd2 : 2'd0) : 2'd2;
	endfunction
	always_ff @(posedge clk) begin
		out_valid <= 1'b0; msg_ack <= 1'b0; lg_next <= 1'b0;
		if (t != 16'hffff) t <= t + 16'd1;
		pop = 1'b0;
		if (in_valid && n != 9'd256) begin q[wp] <= in_data; wp <= wp + 8'd1; end
		if (t >= 16'(GAP)) begin
			if (ml != 4'd0) begin
				out_valid <= 1'b1; out_data <= m[63:56]; m <= {m[55:0], 8'd0}; ml <= ml - 4'd1; t <= 16'd0;
			end else if (lg) begin
				out_valid <= 1'b1; out_data <= lg_data; lg_next <= 1'b1; t <= 16'd0;
				if (lg_last) lg <= 1'b0;
			end else if (n != 9'd0) begin
				logic [7:0] b;
				b = q[rp];
				if (resend && b < 8'h80 && !sx && rs != 8'd0) begin
					out_valid <= 1'b1; out_data <= rs; t <= 16'd0; resend <= 1'b0;      // running status again, the byte stays
				end else begin
					out_valid <= 1'b1; out_data <= b; rp <= rp + 8'd1; t <= 16'd0; pop = 1'b1;
					if (b >= 8'hf8) ;                                                // real time: anywhere
					else if (b == 8'hf0) begin sx <= 1'b1; resend <= 1'b0; end
					else if (b == 8'hf7) sx <= 1'b0;
					else if (b >= 8'h80) begin
						resend <= 1'b0;
						if (b < 8'hf0) rs <= b; else rs <= 8'd0;
						need <= dlen(b);
					end else if (!sx) need <= (need == 2'd0) ? dlen(rs) - 2'd1 : need - 2'd1;   // running status: a new message
				end
			end else if (msg_req && need == 2'd0 && !sx) begin
				msg_ack <= 1'b1; m <= msg; ml <= msg_len; resend <= 1'b1;
			end else if (lg_req && need == 2'd0 && !sx) begin lg <= 1'b1; resend <= 1'b1; end
		end
		n <= n + ((in_valid && n != 9'd256) ? 9'd1 : 9'd0) - (pop ? 9'd1 : 9'd0);
		if (rst) begin wp <= 0; rp <= 0; n <= 0; t <= 16'hffff; rs <= 0; need <= 0; sx <= 0; resend <= 0; ml <= 0; lg <= 0; end
	end
endmodule
