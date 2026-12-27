module top (input logic clk72, rst, strobe, input logic signed [23:0] l, r, input logic use_new, use_ideal, input logic [15:0] ideal, input logic clka, areset,
            output logic [15:0] up_l, output logic [15:0] ol, or_, output logic oce);
	logic signed [15:0] ul, ur;
	interp8 dut (.clk(clk72), .rst(rst), .strobe(strobe), .in_l(l), .in_r(r), .out_l(ul), .out_r(ur));
	assign up_l = ul;
	audio_out ao (.reset(areset), .clk(clka), .sample_rate(1'b0), .flt_rate(32'd7056000), .cx(40'd4258969), .cx0(8'd3), .cx1(8'd3), .cx2(8'd1),
		.cy0(-24'd6216759), .cy1(24'd6143386), .cy2(-24'd2023767), .att(5'd0), .boost(2'd0), .mix(2'd0), .is_signed(1'b1),
		.core_l(use_ideal ? ideal : use_new ? ul : l[23:8]), .core_r(use_ideal ? ideal : use_new ? ur : r[23:8]), .alsa_l(16'd0), .alsa_r(16'd0),
		.i2s_bclk(), .i2s_lrclk(), .i2s_data(), .spdif(), .dac_l(), .dac_r());
	assign ol = ao.al; assign or_ = ao.ar; assign oce = ao.sample_ce;
endmodule
