// Two MIDI inputs into one byte stream, whole messages in turn: an input keeps the output until its message (also a SysEx) is complete, the other one
// waits in its FIFO. Real time bytes pass at any time. After a change of the input the running status is sent again. An input that stops in the
// middle of a message (cable pulled) loses the output after 0.3 s; the rest of a SysEx given up is dropped up to the next status byte.
module midi_merge2 #(parameter int CLK_HZ = 72_000_000) (
	input  logic       clk, rst,
	input  logic [1:0] in_valid,
	input  logic [7:0] in_data [2],
	output logic       out_valid,
	output logic [7:0] out_data
);
	localparam int TMO = CLK_HZ / 10 * 3;
	(* ramstyle = "M10K, no_rw_check" *) logic [7:0] q0 [1024];
	(* ramstyle = "M10K, no_rw_check" *) logic [7:0] q1 [1024];
	logic [9:0] wp [2], rp [2]; logic [7:0] rs [2], hd [2]; // rs: running status of the input, 0 = none; hd: next byte
	logic [1:0] ok, full, sx;                      // hd valid; inside a SysEx
	logic [1:0] need [2];                          // data bytes missing
	logic [7:0] last;                              // status the receiver has in mind
	logic       own, sel; logic [24:0] t;
	function automatic logic [1:0] dlen(input logic [7:0] s);
		dlen = (s[7:5] == 3'b110) ? 2'd1 : (s[7:4] == 4'hf) ? ((s == 8'hf1 || s == 8'hf3) ? 2'd1 : (s == 8'hf2) ? 2'd2 : 2'd0) : 2'd2;
	endfunction
	always_comb for (int i = 0; i < 2; i++) full[i] = (wp[i] + 10'd1) == rp[i];
	always_ff @(posedge clk) begin
		if (in_valid[0] && !full[0]) q0[wp[0]] <= in_data[0];
		if (in_valid[1] && !full[1]) q1[wp[1]] <= in_data[1];
		hd[0] <= q0[rp[0]]; hd[1] <= q1[rp[1]];
	end
	logic [1:0] pop; logic rt0, rt1, mid, take, skip;
	always_comb begin
		rt0 = ok[0] && hd[0] >= 8'hf8; rt1 = ok[1] && hd[1] >= 8'hf8;
		mid = sx[own] || (need[own] != 2'd0);
		sel = rt0 ? 1'b0 : rt1 ? 1'b1 : mid ? own : ok[!own] ? !own : own;     // in turn
		take = ok[sel];
	end
	always_ff @(posedge clk) begin
		logic [7:0] b;
		out_valid <= 1'b0; pop = 2'b00; b = hd[sel]; skip = 1'b0;
		t <= mid ? t + 25'd1 : 25'd0;
		if (take) begin
			if (b >= 8'hf8) begin out_valid <= 1'b1; out_data <= b; pop[sel] = 1'b1; end
			else begin
				t <= 25'd0;
				if (b[7]) begin
					// a status byte ends an unfinished SysEx of this input
					out_valid <= (b != 8'hf7) || sx[sel]; out_data <= b; pop[sel] = 1'b1; own <= sel; last <= (b < 8'hf0) ? b : 8'd0;
					sx[sel] <= (b == 8'hf0); rs[sel] <= (b < 8'hf0) ? b : 8'd0; need[sel] <= (b == 8'hf0 || b == 8'hf7) ? 2'd0 : dlen(b);
				end else if (sx[sel] || need[sel] != 2'd0) begin
					out_valid <= 1'b1; out_data <= b; pop[sel] = 1'b1; if (!sx[sel]) need[sel] <= need[sel] - 2'd1;
				end else if (rs[sel] == 8'd0) pop[sel] = 1'b1;                       // data without a status
				else begin
					own <= sel;
					if (last != rs[sel]) begin out_valid <= 1'b1; out_data <= rs[sel]; last <= rs[sel]; need[sel] <= dlen(rs[sel]); end   // the byte follows
					else begin out_valid <= 1'b1; out_data <= b; pop[sel] = 1'b1; need[sel] <= dlen(rs[sel]) - 2'd1; end
				end
			end
		end else if (mid && t == 25'(TMO)) begin
			if (sx[own]) begin out_valid <= 1'b1; out_data <= 8'hf7; end
			sx[own] <= 1'b0; need[own] <= 2'd0; rs[own] <= 8'd0; last <= 8'd0;
		end
		for (int i = 0; i < 2; i++) begin
			if (in_valid[i] && !full[i]) wp[i] <= wp[i] + 10'd1;
			if (pop[i]) rp[i] <= rp[i] + 10'd1;
			ok[i] <= (rp[i] != wp[i]) && !pop[i] && !(take && sel == 1'(i));
		end
		if (rst) begin
			for (int i = 0; i < 2; i++) begin wp[i] <= 10'd0; rp[i] <= 10'd0; rs[i] <= 8'd0; need[i] <= 2'd0; end
			ok <= 2'b00; sx <= 2'b00; own <= 1'b0; last <= 8'd0; t <= 25'd0; out_valid <= 1'b0;
		end
	end
endmodule
