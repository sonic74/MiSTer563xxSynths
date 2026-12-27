// 8N1 UART receiver (MIDI: 31250 baud)
module uart_rx #(parameter int CLK_HZ = 72_000_000, parameter int BAUD = 31250) (
	input  logic clk, rst, rx,
	output logic [7:0] data, output logic valid
);
	localparam int DIV = CLK_HZ / BAUD;
	logic [2:0]  s;
	logic [15:0] cnt;
	logic [3:0]  bitn;
	logic        busy;
	logic [7:0]  sh;
	always_ff @(posedge clk) begin
		s <= {s[1:0], rx};
		valid <= 1'b0;
		if (!busy) begin
			if (s[2] && !s[1]) begin busy <= 1'b1; cnt <= 16'(DIV / 2); bitn <= 4'd0; end
		end else if (cnt != 16'd0) cnt <= cnt - 16'd1;
		else begin
			cnt <= 16'(DIV - 1);
			bitn <= bitn + 4'd1;
			if (bitn == 4'd0) begin if (s[1]) busy <= 1'b0; end          // false start bit
			else if (bitn <= 4'd8) sh <= {s[1], sh[7:1]};
			else begin busy <= 1'b0; if (s[1]) begin data <= sh; valid <= 1'b1; end end
		end
		if (rst) begin busy <= 1'b0; s <= 3'b111; valid <= 1'b0; end
	end
endmodule
