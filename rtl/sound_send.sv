// MIDI output: the current sound as a single dump of the edit buffer (F0 00 20 33 01 10 10 00 40 <256 bytes> <checksum> F7),
// preceded by bank select and program change if the program was changed at the core itself. 31250 baud, about 90 ms.
module sound_send #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk, rst,
	input  logic        send, with_pc,       // pulse; restarts a dump that is being sent
	input  logic        abort,               // a new sound is being loaded: end the dump early
	input  logic [10:0] program_no,
	input  logic [3:0]  channel,
	output logic [7:0]  eb_addr,             // edit buffer, answer after 2 clocks while eb_ok
	input  logic [7:0]  eb_q,
	input  logic        eb_ok,
	output logic        txd, busy
);
	localparam int DIV = CLK_HZ / 31250;
	logic [8:0]  i; logic [7:0] d; logic [6:0] sum; logic run, pend, pend_pc, stop; logic [2:0] w;
	logic [9:0]  sh; logic [3:0] nb; logic [$clog2(DIV)-1:0] t;
	wire         data = (i >= 9'd14) && (i < 9'd270);
	assign eb_addr = 8'(i - 9'd14);
	assign txd = sh[0];
	assign busy = run || pend || (nb != 4'd0);
	always_comb case (i)
		9'd0: d = {4'hb, channel};  9'd1: d = 8'd32; 9'd2: d = {4'd0, program_no[10:7]}; 9'd3: d = {4'hc, channel}; 9'd4: d = {1'b0, program_no[6:0]};
		9'd5: d = 8'hf0; 9'd7: d = 8'h20; 9'd8: d = 8'h33; 9'd9: d = 8'h01; 9'd10: d = 8'h10; 9'd11: d = 8'h10; 9'd13: d = 8'h40;
		9'd270: d = {1'b0, sum}; 9'd271: d = 8'hf7;
		default: d = data ? {1'b0, eb_q[6:0]} : 8'h00;
	endcase
	always_ff @(posedge clk) begin
		if (nb != 4'd0) begin                                                    // shift register: start, 8 data, stop
			if (t == $bits(t)'(DIV - 1)) begin t <= '0; sh <= {1'b1, sh[9:1]}; nb <= nb - 4'd1; end else t <= t + 1'd1;
		end else if (run) begin
			w <= eb_ok ? ((w == 3'd4) ? w : w + 3'd1) : 3'd0;
			if (stop && i > 9'd5) begin sh <= {1'b1, 8'hf7, 1'b0}; nb <= 4'd10; run <= 1'b0; stop <= 1'b0; end
			else if (stop && i == 9'd5) begin run <= 1'b0; stop <= 1'b0; end
			else if (!data || w == 3'd4) begin
				sh <= {1'b1, d, 1'b0}; nb <= 4'd10; w <= 3'd0;
				if (i == 9'd5) sum <= 7'h60; else if (data) sum <= sum + d[6:0];  // device $10 + command $10 + bank 0 + program $40
				i <= i + 9'd1; if (i == 9'd271) run <= 1'b0;
			end
		end else if (pend) begin run <= 1'b1; stop <= 1'b0; pend <= 1'b0; w <= 3'd0; i <= pend_pc ? 9'd0 : 9'd5; pend_pc <= 1'b0; end
		if (send) begin pend <= 1'b1; pend_pc <= with_pc || (pend && pend_pc); if (run) stop <= 1'b1; end
		if (abort && run) stop <= 1'b1;
		if (abort) pend <= 1'b0;
		if (rst) begin run <= 1'b0; pend <= 1'b0; pend_pc <= 1'b0; stop <= 1'b0; nb <= 4'd0; sh <= '1; t <= '0; w <= 3'd0; i <= 9'd0; end
	end
	initial sh = '1;
endmodule
