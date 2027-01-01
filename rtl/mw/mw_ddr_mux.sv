// Two users of the DDR3 port: a = firmware (mw_rom), b = effects memory. The port changes hands when its user has no request and no data on the way.
module mw_ddr_mux (
	input  logic        clk,
	input  logic        a_rd, a_we, input logic [28:0] a_addr, input logic [63:0] a_din, input logic [7:0] a_be, output logic a_busy, a_valid,
	input  logic        b_rd, b_we, input logic [28:0] b_addr, input logic [63:0] b_din, input logic [7:0] b_be, output logic b_busy, b_valid,   // reads 4 words
	input  logic        DDRAM_BUSY,
	output logic [7:0]  DDRAM_BURSTCNT,
	output logic [28:0] DDRAM_ADDR,
	input  logic        DDRAM_DOUT_READY,
	output logic        DDRAM_RD,
	output logic [63:0] DDRAM_DIN,
	output logic [7:0]  DDRAM_BE,
	output logic        DDRAM_WE
);
	logic own; logic [2:0] left;                     // own: 1 = b; words on the way
	assign DDRAM_RD = own ? b_rd : a_rd;
	assign DDRAM_WE = own ? b_we : a_we;
	assign DDRAM_ADDR = own ? b_addr : a_addr;
	assign DDRAM_DIN = own ? b_din : a_din;
	assign DDRAM_BE = own ? b_be : a_be;
	assign DDRAM_BURSTCNT = own && b_rd ? 8'd4 : 8'd1;
	assign a_busy = DDRAM_BUSY || own, b_busy = DDRAM_BUSY || !own;
	assign a_valid = DDRAM_DOUT_READY && !own, b_valid = DDRAM_DOUT_READY && own;
	always_ff @(posedge clk) begin
		if (DDRAM_RD && !DDRAM_BUSY) left <= own ? 3'd4 : 3'd1;
		else if (DDRAM_DOUT_READY && left != 3'd0) left <= left - 3'd1;
		if (!DDRAM_RD && !DDRAM_WE && left == 3'd0) own <= own ? !(a_rd || a_we) : (b_rd || b_we);
	end
	initial begin own = 1'b0; left = 3'd0; end
endmodule
