module top (input logic clk, il, output logic ce_pix, hs, vs, de, f1, output logic [7:0] r, g, b, output logic [6:0] lcd_ra, input logic [7:0] lcd_rd, input logic strobe, input logic [15:0] l, r_in,
	input logic multi, t_sx, t_sy, t_rd, input logic [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra);
	assign lcd_ra = 7'd0;
	status_video v (.clk, .il, .ce_pix, .hs, .vs, .de, .f1, .r, .g, .b, .program_no(11'd5), .program_name("Init Sound"), .edited(1'b0), .model(16'h2020),
		.midi_channel(5'd1), .ed_on(1'b0), .ed_txt(128'd0), .msg_on(1'b0), .msg(128'd0), .running(1'b1), .rom_bad(1'b0), .rom_loaded(1'b1), .rom_need2(1'b0), .midi(1'b0),
		.cc_valid(1'b0), .cc_num(7'd0), .cc_val(7'd0), .strobe, .l, .r_in, .multi, .t_sx, .t_sy, .t_rd, .t_xa, .t_xd, .t_ya, .t_yd, .t_xq, .t_ra);
endmodule
