// RAM primitives. Behavioural models for simulation, altsyncram for Quartus.
// Read data is registered by the RAM (address latched when rden), output holds otherwise.

// simple dual port: one write port, one read port
module ram_sdp #(parameter int AW = 12, parameter int DW = 24) (
	input  logic          clk,
	input  logic          we,
	input  logic [AW-1:0] wa,
	input  logic [DW-1:0] wd,
	input  logic          re,
	input  logic [AW-1:0] ra,
	output logic [DW-1:0] q
);
`ifdef VERILATOR
	logic [DW-1:0] mem [1 << AW];
	always_ff @(posedge clk) begin
		if (we) mem[wa] <= wd;
		if (re) q <= mem[ra];
	end
`else
	altsyncram #(
		.operation_mode("DUAL_PORT"), .width_a(DW), .widthad_a(AW), .numwords_a(1 << AW),
		.width_b(DW), .widthad_b(AW), .numwords_b(1 << AW),
		.outdata_reg_b("UNREGISTERED"), .address_reg_b("CLOCK0"), .rdcontrol_reg_b("CLOCK0"),
		.read_during_write_mode_mixed_ports("DONT_CARE"), .lpm_type("altsyncram"),
		.intended_device_family("Cyclone V"), .ram_block_type("M10K"), .power_up_uninitialized("FALSE")
	) ram (
		.clock0(clk), .wren_a(we), .address_a(wa), .data_a(wd),
		.rden_b(re), .address_b(ra), .q_b(q),
		.aclr0(1'b0), .aclr1(1'b0), .addressstall_a(1'b0), .addressstall_b(1'b0), .byteena_a(1'b1), .byteena_b(1'b1),
		.clock1(1'b1), .clocken0(1'b1), .clocken1(1'b1), .clocken2(1'b1), .clocken3(1'b1), .data_b({DW{1'b1}}),
		.eccstatus(), .q_a(), .rden_a(1'b1), .wren_b(1'b0)
	);
`endif
endmodule

// true dual port: port A and port B both read/write
module ram_tdp #(parameter int AW = 12, parameter int DW = 24) (
	input  logic          clk,
	input  logic          we_a,
	input  logic          re_a,
	input  logic [AW-1:0] a_a,
	input  logic [DW-1:0] d_a,
	output logic [DW-1:0] q_a,
	input  logic          we_b,
	input  logic          re_b,
	input  logic [AW-1:0] a_b,
	input  logic [DW-1:0] d_b,
	output logic [DW-1:0] q_b
);
`ifdef VERILATOR
	logic [DW-1:0] mem [1 << AW];
	always_ff @(posedge clk) begin
		if (we_a) mem[a_a] <= d_a;
		else if (re_a) q_a <= mem[a_a];
	end
	always_ff @(posedge clk) begin
		if (we_b) mem[a_b] <= d_b;
		else if (re_b) q_b <= mem[a_b];
	end
`else
	altsyncram #(
		.operation_mode("BIDIR_DUAL_PORT"), .width_a(DW), .widthad_a(AW), .numwords_a(1 << AW),
		.width_b(DW), .widthad_b(AW), .numwords_b(1 << AW),
		.outdata_reg_a("UNREGISTERED"), .outdata_reg_b("UNREGISTERED"),
		.address_reg_b("CLOCK0"), .indata_reg_b("CLOCK0"), .wrcontrol_wraddress_reg_b("CLOCK0"),
		.read_during_write_mode_port_a("NEW_DATA_NO_NBE_READ"), .read_during_write_mode_port_b("NEW_DATA_NO_NBE_READ"),
		.read_during_write_mode_mixed_ports("DONT_CARE"), .lpm_type("altsyncram"),
		.intended_device_family("Cyclone V"), .ram_block_type("M10K"), .power_up_uninitialized("FALSE")
	) ram (
		.clock0(clk),
		.wren_a(we_a), .rden_a(re_a | we_a), .address_a(a_a), .data_a(d_a), .q_a(q_a),
		.wren_b(we_b), .rden_b(re_b | we_b), .address_b(a_b), .data_b(d_b), .q_b(q_b),
		.aclr0(1'b0), .aclr1(1'b0), .addressstall_a(1'b0), .addressstall_b(1'b0), .byteena_a(1'b1), .byteena_b(1'b1),
		.clock1(1'b1), .clocken0(1'b1), .clocken1(1'b1), .clocken2(1'b1), .clocken3(1'b1), .eccstatus()
	);
`endif
endmodule
