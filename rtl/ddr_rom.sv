// ROM image in DDR3: byte writes from the HPS download, 32 bit word reads (low 24 bits used)
module ddr_rom (
	input  logic        clk,
	input  logic        reset,
	// download
	input  logic        dl_wr,
	input  logic [20:0] dl_addr,
	input  logic [7:0]  dl_data,
	output logic        dl_wait,
	// read port
	input  logic        req,            // held until ack
	input  logic [18:0] addr,
	output logic        ack,
	output logic [23:0] data,
	// DDR3
	input  logic        DDRAM_BUSY,
	output logic [7:0]  DDRAM_BURSTCNT,
	output logic [28:0] DDRAM_ADDR,
	input  logic [63:0] DDRAM_DOUT,
	input  logic        DDRAM_DOUT_READY,
	output logic        DDRAM_RD,
	output logic [63:0] DDRAM_DIN,
	output logic [7:0]  DDRAM_BE,
	output logic        DDRAM_WE
);
	assign DDRAM_BURSTCNT = 8'd1;
	logic        pend;                   // write waiting for the bus
	logic [20:0] wa; logic [7:0] wd;
	logic        waiting, half, stale;   // stale: the reader gave up (reset), drop the data that is still coming
	assign dl_wait = pend | dl_wr;
	always_ff @(posedge clk) begin
		ack <= 1'b0;
		if (dl_wr) begin pend <= 1'b1; wa <= dl_addr; wd <= dl_data; end
		if (!DDRAM_BUSY) begin DDRAM_WE <= 1'b0; DDRAM_RD <= 1'b0; end
		if (!DDRAM_WE && !DDRAM_RD) begin
			if (pend) begin
				pend <= 1'b0; DDRAM_WE <= 1'b1;
				DDRAM_ADDR <= {4'b0011, 7'd0, wa[20:3]};     // 0x30000000, core memory region
				DDRAM_DIN <= {8{wd}};
				DDRAM_BE <= 8'd1 << wa[2:0];
			end else if (req && !ack && !waiting) begin
				DDRAM_RD <= 1'b1; waiting <= 1'b1; stale <= 1'b0; half <= addr[0]; DDRAM_BE <= 8'hff;
				DDRAM_ADDR <= {4'b0011, 7'd0, addr[18:1]};
			end
		end
		if (waiting && !req) stale <= 1'b1;
		if (waiting && DDRAM_DOUT_READY) begin
			waiting <= 1'b0; ack <= req && !stale; data <= half ? DDRAM_DOUT[55:32] : DDRAM_DOUT[23:0];
		end
		if (reset) begin DDRAM_WE <= 1'b0; DDRAM_RD <= 1'b0; waiting <= 1'b0; ack <= 1'b0; pend <= 1'b0; end
	end
endmodule
