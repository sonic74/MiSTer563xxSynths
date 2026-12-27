// Finds Access Virus single dumps in a byte stream (.syx or .mid, the container does not matter):
//   (F0 [length]) 00 20 33 01 <device> 10 <bank> <program> <256 data bytes> <checksum> F7
// and stores them one after the other as user sounds, in the layout of the ROM image, see virus_host.sv (3 bytes per 32 bit word).
// TI dumps are longer, their first 256 bytes are used. Bank and program number in the file are ignored.
module preset_loader (
	input  logic        clk,
	input  logic        start,               // new file
	input  logic        stop,                // end of file
	input  logic        wr,
	input  logic [7:0]  data,
	output logic        mem_wr,
	output logic [19:0] mem_addr,            // byte address in the ROM image, user sounds start at word $18000
	output logic [7:0]  mem_data,
	output logic [10:0] count,               // user sounds available, 0..1024
	output logic        loaded, failed       // pulses at the end of a file
);
	logic [3:0]  hs;                         // header bytes matched, 8 = data
	logic [8:0]  n;                          // data byte
	logic [6:0]  w; logic [1:0] b;           // word, byte in word
	logic [10:0] slot;
	logic        name_ok;
	always_ff @(posedge clk) begin
		mem_wr <= 1'b0; loaded <= 1'b0; failed <= 1'b0;
		if (start) begin hs <= 4'd0; slot <= 11'd0; end
		else if (stop) begin
			hs <= 4'd0;
			if (slot != 11'd0) begin count <= slot; loaded <= 1'b1; end else failed <= 1'b1;
		end else if (wr) begin
			if (hs == 4'd8) begin
				if (data[7]) hs <= 4'd0;                                     // cut off dump
				else begin
					mem_wr <= !slot[10]; mem_data <= data;
					mem_addr <= 20'h60000 + {slot[9:0], w, 2'd0} + (20'd2 - b);  // first byte in bits 23..16
					n <= n + 9'd1;
					if (b == 2'd2) begin b <= 2'd0; w <= w + 7'd1; end else b <= b + 2'd1;
					if (n == 9'd240) name_ok <= (data >= 8'h20);
					if (n == 9'd255) begin hs <= 4'd0; if (name_ok && !slot[10]) slot <= slot + 11'd1; end
				end
			end else begin
				n <= 9'd0; w <= 7'd0; b <= 2'd0;
				case (hs)
					4'd1: hs <= (data == 8'h20) ? 4'd2 : (data == 8'h00) ? 4'd1 : 4'd0;
					4'd2: hs <= (data == 8'h33) ? 4'd3 : (data == 8'h00) ? 4'd1 : 4'd0;
					4'd3: hs <= (data == 8'h01) ? 4'd4 : (data == 8'h00) ? 4'd1 : 4'd0;
					4'd4: hs <= data[7] ? 4'd0 : 4'd5;                       // device id
					4'd5: hs <= (data == 8'h10) ? 4'd6 : (data == 8'h00) ? 4'd1 : 4'd0;
					4'd6, 4'd7: hs <= data[7] ? 4'd0 : hs + 4'd1;            // bank, program
					default: hs <= (data == 8'h00) ? 4'd1 : 4'd0;
				endcase
			end
		end
	end
	initial begin hs = 4'd0; count = 11'd0; slot = 11'd0; loaded = 1'b0; failed = 1'b0; mem_wr = 1'b0; end
endmodule
