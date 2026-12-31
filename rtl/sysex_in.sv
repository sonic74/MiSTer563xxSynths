// SysEx of the Access Virus from the MIDI stream: F0 00 20 33 01 <device> <command> ...
//   10 <bank> <program> <256 data> <checksum>   single dump      11 ...   multi dump     (a TI dump goes on behind the checksum, the rest is ignored)
//   70/71/72 <part> <parameter> <value>          parameter change, page A, B, C
// A dump is kept here until its checksum is right, then it is copied to DDR3: to the edit buffer slots (bank 0) or over the sound or multi with this number
// (bank 1 = A ...), which lasts until the ROM image is loaded again. Only then virus_host is told, in the order of the other MIDI events.
// Event: 1 page[1:0] part[6:0] parameter[6:0] value[6:0]  or  0 multi 0 bank[6:0] program[6:0] at bits 23, 22, 13:7, 6:0
module sysex_in (
	input  logic        clk, rst,
	input  logic        valid,
	input  logic [7:0]  data,
	input  logic [10:0] user_count,           // sounds behind banks A and B
	input  logic        have_multi,
	input  logic [17:0] multi_at,
	output logic        mem_req,              // byte write, held until mem_ack
	output logic [19:0] mem_addr,
	output logic [7:0]  mem_data,
	input  logic        mem_ack,
	output logic        ev_req,               // held until ev_ack
	output logic [23:0] ev,
	input  logic        ev_ack
);
	localparam logic [17:0] SLOTS = 18'h3c000;    // edit buffers: 0-15 parts, 16 single mode, 17 multi
	(* ramstyle = "M10K, no_rw_check" *) logic [7:0] buff [512];     // two dumps: one is received while the other one is copied
	typedef enum logic [2:0] { IDLE, HEAD, PARAM, DATA, CHECK } state_t;
	state_t     state;
	logic [2:0] hs; logic [7:0] n; logic [6:0] sum, bank, prog; logic multi, half; logic [1:0] page;
	logic       copying, chalf, cmulti, rd; logic [6:0] cbank, cprog; logic [7:0] cn, cq; logic [6:0] cw; logic [1:0] cb;
	logic [17:0] dest; logic dest_ok;
	always_comb begin
		dest_ok = 1'b0; dest = SLOTS;
		if (cbank == 7'd0) begin
			dest_ok = cmulti || cprog < 7'd16 || cprog == 7'h40;
			dest = SLOTS + {(cmulti ? 5'd17 : (cprog == 7'h40) ? 5'd16 : {1'b0, cprog[3:0]}), 7'd0};
		end else if (cmulti) begin
			dest_ok = have_multi && cbank == 7'd1;
			dest = multi_at + {cprog, 6'd0} + {cprog, 4'd0} + {cprog, 2'd0} + {cprog, 1'd0};
		end else begin
			dest_ok = cbank <= 7'd10 && ({1'b0, 4'(cbank - 7'd1), cprog} < 12'd256 + {1'b0, user_count});
			dest = 18'h10000 + {4'(cbank - 7'd1), cprog, 7'd0};
		end
	end
	always_ff @(posedge clk) begin
		if (valid && state == DATA && !data[7]) buff[{half, n}] <= data;
		cq <= buff[{chalf, cn}];
	end
	always_ff @(posedge clk) begin
		if (ev_ack) ev_req <= 1'b0;
		if (valid && data < 8'hf8) begin                                      // real time bytes may come in between
			if (data == 8'hf0) begin state <= HEAD; hs <= 3'd0; sum <= 7'd0; end
			else if (data[7]) state <= IDLE;
			else begin
				sum <= sum + data[6:0];
				case (state)
					HEAD: begin
						hs <= hs + 3'd1;
						case (hs)
							3'd0: if (data != 8'h00) state <= IDLE;
							3'd1: if (data != 8'h20) state <= IDLE;
							3'd2: if (data != 8'h33) state <= IDLE;
							3'd3: begin sum <= 7'd0; if (data != 8'h01) state <= IDLE; end
							3'd4: ;                                                   // device id
							3'd5: begin
								multi <= data[0]; page <= data[1:0];
								if (data[6:1] == 6'h08) ; else if (data[6:2] == 5'h1c && data[1:0] != 2'd3) begin state <= PARAM; hs <= 3'd0; end else state <= IDLE; end
							3'd6: bank <= data[6:0];
							default: begin prog <= data[6:0]; n <= 8'd0; state <= DATA; end
						endcase
					end
					PARAM: begin
						hs <= hs + 3'd1;
						case (hs)
							3'd0: bank <= data[6:0];
							3'd1: prog <= data[6:0];
							default: begin state <= IDLE; ev_req <= 1'b1; ev <= {1'b1, page, bank, prog, data[6:0]}; end
						endcase
					end
					DATA: begin n <= n + 8'd1; if (n == 8'd255) state <= CHECK; end
					CHECK: begin
						state <= IDLE;
						if (data[6:0] == sum && !copying) begin copying <= 1'b1; chalf <= half; half <= !half; cmulti <= multi; cbank <= bank; cprog <= prog; cn <= 8'd0; cw <= 7'd0; cb <= 2'd0; rd <= 1'b0; end
					end
					default: ;
				endcase
			end
		end
		if (copying) begin
			rd <= 1'b1;
			if (!dest_ok) copying <= 1'b0;
			else if (!rd) ;                                                   // cq follows cn
			else if (!mem_req) begin mem_req <= 1'b1; mem_data <= cq; mem_addr <= {dest + 18'(cw), 2'd2 - cb}; end
			else if (mem_ack) begin
				mem_req <= 1'b0; rd <= 1'b0; cn <= cn + 8'd1;
				if (cb == 2'd2) begin cb <= 2'd0; cw <= cw + 7'd1; end else cb <= cb + 2'd1;
				if (cn == 8'd255) begin copying <= 1'b0; ev_req <= 1'b1; ev <= {1'b0, cmulti, 8'd0, cbank, cprog}; end
			end
		end
		if (rst) begin state <= IDLE; copying <= 1'b0; mem_req <= 1'b0; ev_req <= 1'b0; half <= 1'b0; end
	end
endmodule
