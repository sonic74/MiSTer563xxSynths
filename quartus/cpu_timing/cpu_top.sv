// size / timing test wrapper for cpu32: registers around it, all outputs folded into a few pins
module cpu_top(input logic clk, input logic [31:0] din, output logic [31:0] dout);
	logic rst = 1; logic [7:0] rc = 0;
	always_ff @(posedge clk) begin rc <= rc + (rc != 8'hff); rst <= rc != 8'hff; end
	logic [31:0] d1, d2;
	always_ff @(posedge clk) begin d1 <= din; d2 <= {d1[30:0], d1[31]} ^ din; end
	logic bus_req, bus_we, bus_prog, irq_ack, ro, st, ins, bad; logic [1:0] bus_sz; logic [31:0] bus_addr, bus_wdata, pc; logic [2:0] al;
	cpu32 cpu(.clk, .rst, .ce(1'b1), .reset_pc(32'h100100), .reset_sp(32'h0), .bus_req, .bus_we, .bus_prog, .bus_sz, .bus_addr, .bus_wdata,
		.bus_rdata(d1), .bus_ack(d2[0]), .irq_level(d2[3:1]), .irq_vector(d2[11:4]), .irq_ack, .irq_ack_level(al),
		.reset_out(ro), .stopped(st), .dbg_hold(1'b0), .dbg_insn(ins), .dbg_pc(pc), .dbg_bad(bad));
	always_ff @(posedge clk) dout <= bus_addr ^ bus_wdata ^ pc ^ {bus_req, bus_we, bus_prog, irq_ack, ro, st, ins, bad, bus_sz, al, 19'd0};
endmodule
