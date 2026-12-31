// Front panel controller (PIC) of the Microwave II on the QSPI, as gearmulator's xtPic: when queue entry 0 goes out, the receive RAM
// gets 'M' 'W', the encoder addresses and movements, the buttons, the volume pot and 'x' (an XT). Command $10 = LCD text,
// $18 = text and, if entry 7 is $14, LEDs in entries 8-11. LCD: 2 x 40 characters written one after the other.
module mw_pic (
	input  logic        clk,
	input  logic        rst,
	input  logic        spi_tx,
	input  logic [3:0]  spi_idx,
	input  logic [15:0] spi_data,
	output logic        spi_rx_we,
	output logic [3:0]  spi_rx_idx,
	output logic [15:0] spi_rx_data,

	input  logic [9:0]  buttons,          // pressed = 1: Play Store Recall Compare Undo Utility Power Glide FilterAmplifier Sync (the last three not in gearmulator)
	input  logic [7:0]  enc [8],          // encoder movements since the last read (two's complement)
	output logic [7:0]  enc_taken,        // the movements were read

	// LCD text and LEDs for the screen
	input  logic [6:0]  lcd_ra,
	output logic [7:0]  lcd_rd,
	output logic [31:0] leds,
	output logic        lcd_changed,
	output logic [55:0] lcd_loc,          // characters 0, 1 and 15-19: "[D" and "A005]" of "[Dumping Sound A005]"
	output logic [39:0] lcd_title,         // characters 0-4
	output logic [31:0] lcd_demo           // characters 2, 14-16: "D" and "002" of "  Demo Multi  002"
);
	logic [7:0]  lcd [80];
	initial for (int i = 0; i < 80; i++) lcd[i] = 8'h20;
	logic [6:0]  pos;
	logic [15:0] cmd0;
	logic        hasled;
	logic [4:0]  fill;                    // receive RAM entry being written, 16 = none
	assign lcd_rd = lcd[lcd_ra];

	function automatic logic [15:0] rxword(input logic [3:0] i);
		logic [7:0] bt;
		bt = ~{1'b0, buttons[6:0]};
		case (i)
			4'd0: rxword = 16'h004d;    // 'M'
			4'd1: rxword = 16'h0057;    // 'W'
			4'd2: rxword = 16'h0030;
			4'd3: rxword = {8'd0, enc[0]}; 4'd4: rxword = {8'd0, enc[1]}; 4'd5: rxword = {8'd0, enc[2]}; 4'd6: rxword = {8'd0, enc[3]};
			4'd7: rxword = 16'h0038;
			4'd8: rxword = {8'd0, enc[4]}; 4'd9: rxword = {8'd0, enc[5]}; 4'd10: rxword = {8'd0, enc[6]}; 4'd11: rxword = {8'd0, enc[7]};
			4'd12: rxword = {8'd0, buttons[8:7], bt[5:0]};         // the last three buttons are sent as 1 when pressed
			4'd13: rxword = {10'd0, bt[6], buttons[9], 4'd0};
			4'd14: rxword = 16'd255;
			default: rxword = 16'h0078; // 'x'
		endcase
	endfunction

	always_ff @(posedge clk) begin
		spi_rx_we <= 1'b0; enc_taken <= 8'd0; lcd_changed <= 1'b0;
		if (rst) begin
			pos <= 0; cmd0 <= 0; hasled <= 0; fill <= 5'd16; leds <= 0;
		end else begin
			if (fill != 5'd16) begin
				spi_rx_we <= 1'b1; spi_rx_idx <= fill[3:0]; spi_rx_data <= rxword(fill[3:0]);
				fill <= fill + 5'd1;
				if (fill == 5'd15) enc_taken <= 8'hff;
			end
			if (spi_tx) begin
				logic [7:0] ch;
				logic cw;
				ch = 8'd0; cw = 1'b0;
				if (spi_idx == 4'd0) begin fill <= 5'd0; cmd0 <= spi_data; end
				else if (spi_idx == 4'd1 && cmd0 == 16'h10) begin
					if (spi_data == 16'h80) pos <= 7'd0;
				end else if (cmd0 == 16'h10) begin ch = spi_data[7:0]; cw = 1'b1; end
				else if (cmd0 == 16'h18) begin
					if (spi_idx == 4'd7) hasled <= spi_data == 16'h14;
					if (spi_idx == 4'd7 ? spi_data == 16'h14 : hasled) begin
						if (spi_idx >= 4'd1 && spi_idx <= 4'd6) begin ch = spi_data[7:0]; cw = 1'b1; end
						if (spi_idx >= 4'd8 && spi_idx <= 4'd11) leds[(spi_idx - 4'd8) * 8 +: 8] <= spi_data[7:0];
					end else begin ch = spi_data[7:0]; cw = 1'b1; end
				end
				if (cw && ch != 8'd0) begin
					if (lcd[pos] != ch) lcd_changed <= 1'b1;
					lcd[pos] <= ch;
					case (pos)
						7'd0: lcd_loc[55:48] <= ch; 7'd1: lcd_loc[47:40] <= ch; 7'd15: lcd_loc[39:32] <= ch; 7'd16: lcd_loc[31:24] <= ch;
						7'd17: lcd_loc[23:16] <= ch; 7'd18: lcd_loc[15:8] <= ch; 7'd19: lcd_loc[7:0] <= ch;
						default: ;
					endcase
					case (pos)
						7'd2: lcd_demo[31:24] <= ch; 7'd14: lcd_demo[23:16] <= ch; 7'd15: lcd_demo[15:8] <= ch; 7'd16: lcd_demo[7:0] <= ch;
						default: ;
					endcase
					if (pos < 7'd5) lcd_title[8 * (3'd4 - pos[2:0]) +: 8] <= ch;
					pos <= pos == 7'd79 ? 7'd0 : pos + 7'd1;
				end
			end
		end
	end
endmodule
