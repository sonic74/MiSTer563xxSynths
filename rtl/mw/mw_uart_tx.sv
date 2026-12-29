// 8N1 transmitter with a small FIFO (MIDI out)
module mw_uart_tx #(parameter int CLK_HZ = 72_000_000, parameter int BAUD = 31250) (
	input  logic clk, rst,
	input  logic valid, input logic [7:0] data,
	output logic tx
);
	localparam int DIV = CLK_HZ / BAUD;
	logic [7:0] q [16]; logic [3:0] wp, rp; logic [4:0] n;
	logic [9:0] sh; logic [3:0] nb; logic [$clog2(DIV)-1:0] t;
	always_ff @(posedge clk) begin
		if (valid && n != 5'd16) begin q[wp] <= data; wp <= wp + 4'd1; end
		if (nb == 4'd0) begin
			tx <= 1'b1;
			if (n != 5'd0) begin sh <= {1'b1, q[rp], 1'b0}; rp <= rp + 4'd1; nb <= 4'd10; t <= '0; end
		end else begin
			tx <= sh[0];
			if (t == $bits(t)'(DIV - 1)) begin t <= '0; sh <= {1'b1, sh[9:1]}; nb <= nb - 4'd1; end else t <= t + 1'd1;
		end
		n <= n + ((valid && n != 5'd16) ? 5'd1 : 5'd0) - ((nb == 4'd0 && n != 5'd0) ? 5'd1 : 5'd0);
		if (rst) begin wp <= 0; rp <= 0; n <= 0; nb <= 0; tx <= 1'b1; end
	end
endmodule
