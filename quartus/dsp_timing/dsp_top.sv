// timing test wrapper: registers around the dsp56303 so that IO does not dominate
module dsp_top(input logic clk, input logic [31:0] din, output logic [31:0] dout);
	logic rst = 1; logic [7:0] rc = 0;
	always_ff @(posedge clk) begin rc <= rc + (rc != 8'hff); rst <= rc != 8'hff; end
	logic [31:0] d1;
	always_ff @(posedge clk) d1 <= din;
	logic [23:0] al, ar; logic st, txe; logic [23:0] txd;
	dsp56303 dsp(.clk, .rst, .reset_pc(24'h100), .h_we(d1[0]), .h_space(d1[2:1]), .h_addr({d1[31:16], 8'h0}), .h_wdata(d1[23:0]),
		.host_rx_wr(d1[3]), .host_rx_data({d1[4], d1[31:8]}), .host_rx_full(), .host_rx_count(), .host_tx_rd(d1[5]), .host_tx_data(txd), .host_tx_empty(txe),
		.host_flags_out(), .audio_l(al), .audio_r(ar), .audio_strobe(st), .dbg_retire(), .dbg_retire_pc(), .dbg_unimpl(), .dbg_ce());
	always_ff @(posedge clk) dout <= {al[23:16] ^ ar[23:16] ^ txd[23:16], al[15:0] ^ ar[15:0] ^ txd[15:0], st, txe};
endmodule
