module top (input logic clk, il, output logic ce_pix, hs, vs, de, f1, output logic [7:0] r, g, b, output logic [6:0] lcd_ra, input logic [7:0] lcd_rd, input logic strobe, input logic [15:0] l, r_in,
	input logic wv_we, rs_we, lv_we, multi, input logic [1:0] lv_c, input logic [16:0] wv_a, input logic [7:0] wv_d, input logic [4:0] rs_k, input logic [8:0] rs_w, input logic [3:0] lv_n, input logic shift, demo, nomsg, input logic [31:0] leds);
	mw_video v (.clk, .il, .ce_pix, .hs, .vs, .de, .f1, .r, .g, .b, .lcd_ra, .lcd_rd, .leds(leds == 0 ? 32'h8000_1235 : leds), .shift, .panel_off(demo), .rom_bad(1'b0), .rom_loaded(1'b1), .rom_need2(1'b0), .msg(nomsg ? 4'd0 : 4'd1), .strobe, .l, .r_in,
		.wv_we, .wv_a, .wv_d, .rs_we, .rs_k, .rs_w, .lv_we, .lv_n, .lv_c, .multi);
endmodule
