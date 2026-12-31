module top (input logic clk, il, output logic ce_pix, hs, vs, de, f1, output logic [7:0] r, g, b, output logic [6:0] lcd_ra, input logic [7:0] lcd_rd, input logic strobe, input logic [15:0] l, r_in);
	mw_video v (.clk, .il, .ce_pix, .hs, .vs, .de, .f1, .r, .g, .b, .lcd_ra, .lcd_rd, .leds(32'h8000_1235), .rom_bad(1'b0), .rom_loaded(1'b1), .rom_need2(1'b0), .msg(4'd1), .strobe, .l, .r_in);
endmodule
