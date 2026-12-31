// Firmware of the Virus A as two .mid files, in any order: decodes them into a second area of the DDR3 and builds
// the ROM image from it (layout: see virus_host.sv), when both halves are complete.
// Packets: F0 [length] 00 20 33 <device> 50 <x> <y> <data> <checksum> F7. Data: 128 nibbles, low one first. With one byte only and x = 7F: y = sector of 32 KB for
// the data behind it (7E = end of the file).
// Raw byte a is kept at {1, a[18:1], 0, a[0]}: two bytes per 32 bit word, as the read port has only 24 bits.
module mid_rom (
	input  logic        clk, reset,
	input  logic        start, stop,         // of a .mid file
	input  logic        wr,
	input  logic [7:0]  data,
	output logic        mem_wr,
	output logic [20:0] mem_addr,
	output logic [7:0]  mem_data,
	input  logic        mem_wait,
	output logic        rd_req,              // held until rd_ack
	output logic [18:0] rd_addr,
	input  logic        rd_ack,
	input  logic [23:0] rd_data,
	output logic        busy,                // building the image
	output logic        done,                // pulse: image complete
	output logic        bad,                 // last file unusable
	output logic        need2                // one half is there, the other one is missing
);
	// ---- file -> raw bytes
	logic [2:0]  hs;                         // header bytes matched, 6 = hi came, 7 = data
	logic        sec, bp0, act, err, fin, h1; logic [3:0] lo; logic [6:0] sum, last_, snum;
	logic [18:0] ra; logic [11:0] pk; logic [1:0] have; logic [7:0] cnt;
	logic        p_wr; logic [20:0] p_addr; logic [7:0] p_data;
	logic        go;
	always_ff @(posedge clk) begin
		p_wr <= 1'b0; go <= 1'b0;
		if (start) begin hs <= 3'd0; err <= 1'b0; fin <= 1'b0; act <= 1'b0; pk <= 12'd0; bad <= 1'b0; end
		else if (stop) begin
			hs <= 3'd0; act <= 1'b0;
			if (fin && !err && pk == 12'd3584) begin have[h1] <= 1'b1; go <= have[!h1]; end
			else bad <= 1'b1;
		end else if (wr) begin
			case (hs)
				3'd0: if (data == 8'h00) hs <= 3'd1;
				3'd1: hs <= data == 8'h20 ? 3'd2 : data == 8'h00 ? 3'd1 : 3'd0;
				3'd2: hs <= data == 8'h33 ? 3'd3 : data == 8'h00 ? 3'd1 : 3'd0;
				3'd3: hs <= data[7] ? 3'd0 : 3'd4;
				3'd4: begin hs <= data == 8'h50 ? 3'd5 : data == 8'h00 ? 3'd1 : 3'd0; sum <= 7'h50; end
				3'd5: begin sec <= data == 8'h7f; hs <= data[7] ? 3'd0 : 3'd6; sum <= sum + data[6:0]; end
				3'd6: begin hs <= data[7] ? 3'd0 : 3'd7; last_ <= data[6:0]; snum <= data[6:0]; bp0 <= 1'b0; cnt <= 8'd0; end
				default:
					if (data[7]) begin                                           // F7: the byte before was the checksum
						hs <= 3'd0;
						if (data != 8'hf7 || last_ != sum) err <= 1'b1;
						else if (sec && cnt == 8'd2) begin                       // sector header; its byte written as data is overwritten or not used
							act <= snum[6:4] == 3'd0; fin <= snum == 7'h7e;
							if (snum[6:4] == 3'd0) begin ra <= {snum[3:0], 15'd0}; h1 <= snum[3]; have[snum[3]] <= 1'b0; end
						end else if (cnt != 8'd129) err <= 1'b1;
						else if (act) pk <= pk + 12'd1;
					end else begin
						sum <= sum + last_; last_ <= data[6:0]; bp0 <= !bp0; lo <= data[3:0]; if (cnt != 8'hff) cnt <= cnt + 8'd1;
						if (bp0 && act) begin
							p_wr <= 1'b1; p_data <= {data[3:0], lo}; p_addr <= {1'b1, ra[18:1], 1'b0, ra[0]}; ra <= ra + 19'd1;
						end
					end
			endcase
		end
		if (st == FAIL) begin bad <= 1'b1; have <= 2'b00; end
		if (reset) begin hs <= 3'd0; have <= 2'b00; bad <= 1'b0; act <= 1'b0; end
	end
	assign need2 = ^have;

	// ---- raw bytes -> image. RD reads raw byte r into b, WR writes byte wd to word d, place 2 - bp; both go on with state ret
	typedef enum logic [4:0] {IDLE, RD, RDW, WR, WRW, C_TOP, C_HD, C_N1, C_N2, C_ITEM, C_PUT, COPY, COPYW, COPYN, SONG, SONG2, S_F7, DIV, MCHK, MCHK2, SEL, HEAD, HEADW, FAIL} st_t;
	st_t st, ret;
	logic [18:0] r, base, songp; logic [17:0] tag; logic tv; logic [15:0] pair;
	wire  [7:0]  b = r[0] ? pair[15:8] : pair[7:0];
	logic [17:0] d; logic [1:0] bp; logic [7:0] wd; logic c_wr;
	logic [2:0]  lastc, c; logic [15:0] n; logic [16:0] k; logic [23:0] v, size, addr; logic [16:0] slen;
	logic [16:0] left, slen2;                // bytes to copy, then zeros up to the end of the word
	logic [8:0]  item; logic [1:0] phase;    // 0 singles, 1 song, 2 multis
	logic [16:0] len; logic [17:0] at, mat; logic [15:0] div; logic haves, havem;
	logic [3:0]  hw;
	wire  [17:0] floor_ = 18'h800 + slen;
	assign busy = st != IDLE;
	assign mem_wr = p_wr | c_wr;
	assign mem_addr = c_wr ? {1'b0, d, 2'd2 - bp} : p_addr;
	assign mem_data = c_wr ? wd : p_data;
	logic [23:0] hv;
	always_comb case (hw)
		4'd0: hv = 24'h524956; 4'd1: hv = size; 4'd2: hv = addr; 4'd3: hv = 24'(slen); 4'd4: hv = 24'd2;
		4'd5: hv = haves ? 24'(len) : 24'd0; 4'd6: hv = haves ? 24'(at) : 24'd0; 4'd7: hv = havem ? 24'(mat) : 24'd0; default: hv = havem ? 24'd128 : 24'd0;
	endcase
	always_ff @(posedge clk) begin
		c_wr <= 1'b0; done <= 1'b0;
		case (st)
			IDLE: if (go) begin tv <= 1'b0; r <= 19'h18000; c <= 3'd0; k <= 17'd0; st <= RD; ret <= C_TOP; end
			RD: if (tv && tag == r[18:1]) st <= ret; else if (!mem_wait) begin rd_req <= 1'b1; rd_addr <= {1'b1, r[18:1]}; st <= RDW; end
			RDW: if (rd_ack) begin rd_req <= 1'b0; pair <= rd_data[15:0]; tag <= r[18:1]; tv <= 1'b1; st <= ret; end
			WR: if (!mem_wait) begin c_wr <= 1'b1; st <= WRW; end
			WRW: if (!c_wr) begin bp <= bp == 2'd2 ? 2'd0 : bp + 2'd1; if (bp == 2'd2) d <= d + 18'd1; st <= ret; end
			// program: chunks of 32 KB: number of chunks behind it, words + 256 (high byte), low byte, words. Words: size, address, boot code, command stream
			C_TOP: begin lastc <= b[2:0]; st <= (b >= 8'd1 && b <= 8'd4) ? C_HD : FAIL; end
			C_HD: if (b != 8'(lastc - c)) st <= FAIL; else begin r <= r + 19'd1; st <= RD; ret <= C_N1; end
			C_N1: begin n[15:8] <= b - 8'd1; r <= r + 19'd1; st <= RD; ret <= C_N2; end
			C_N2: begin n[7:0] <= b; r <= r + 19'd1; bp <= 2'd0; st <= C_ITEM; end
			C_ITEM:
				if (n == 16'd0) begin
					if (c == lastc) begin
						slen <= k - 17'd2 - size[16:0];
						st <= (size > 24'h400 || k < 17'd2 + size[16:0] || k - 17'd2 - size[16:0] > 17'hf800) ? FAIL : SEL; phase <= 2'd0; item <= 9'd0;
					end else begin c <= c + 3'd1; r <= {4'd4 + 4'(c), 15'd0}; st <= RD; ret <= C_HD; end
				end else begin
					if (k == 17'd2 && bp == 2'd0) d <= 18'h400;
					if (k >= 17'd2 && k == 17'd2 + size[16:0] && bp == 2'd0) d <= 18'h800;
					st <= RD; ret <= C_PUT;
				end
			C_PUT: begin
				v <= {v[15:0], b}; r <= r + 19'd1; wd <= b;
				if (bp == 2'd2) begin n <= n - 16'd1; k <= k + 17'd1; if (k == 17'd0) size <= {v[15:0], b}; if (k == 17'd1) addr <= {v[15:0], b}; end
				if (k < 17'd2) begin bp <= bp == 2'd2 ? 2'd0 : bp + 2'd1; st <= C_ITEM; end
				else if (k[16] || size > 24'h400) st <= FAIL;
				else begin st <= WR; ret <= C_ITEM; end
			end
			// what to copy next
			SEL: begin
				bp <= 2'd0; item <= item + 9'd1; left <= 17'd256; st <= COPY;
				case (phase)
					2'd0: if (item == 9'd256) begin r <= 19'h60002; st <= RD; ret <= SONG; len <= 17'd0; songp <= 19'h60002; haves <= 1'b0; havem <= 1'b0; at <= 18'h10000; end
					      else begin r <= {4'd10 + 4'(item[7]), item[6:0], 8'd0}; d <= {3'b010, item[7:0], 7'd0}; end
					2'd1: begin r <= songp; d <= at; left <= len; phase <= 2'd2; end
					default: if (item == 9'd128) begin hw <= 4'd0; st <= HEAD; end else r <= {4'd9, item[6:0], 8'd0};
				endcase
			end
			COPY: if (left != 17'd0) begin st <= RD; ret <= COPYW; end else if (bp != 2'd0) begin wd <= 8'd0; st <= WR; ret <= COPY; end
			      else if (phase == 2'd2 && item == 9'd0) begin r <= 19'h48004; st <= RD; ret <= MCHK; end
			      else st <= SEL;
			COPYW: begin wd <= b; r <= r + 19'd1; left <= left - 17'd1; st <= WR; ret <= COPY; end
			// demo song: DSP packets F0 .. F7 and MIDI messages, each followed by a delay, up to FC
			SONG: begin
				ret <= SONG2; st <= RD;
				if (len == 17'd0 && b != 8'hf0) begin st <= DIV; len <= 17'd0; div <= 16'hffff; end
				else if (b == 8'hfc) begin len <= 17'(r - songp) + 17'd1; left <= 17'(r - songp) + 17'd1; div <= 16'd0; st <= DIV; end
				else if (b == 8'hf0) begin r <= r + 19'd1; ret <= S_F7; end
				else if (b == 8'hfe) r <= r + 19'd2;
				else if (b[7:4] == 4'hc || b[7:4] == 4'hd) r <= r + 19'd3;
				else if ((b[7] && b < 8'hf0) || b == 8'hf1) r <= r + 19'd4;
				else begin st <= DIV; len <= 17'd0; div <= 16'hffff; end
			end
			SONG2: begin len <= 17'd1; st <= SONG; if (r - songp > 19'd65530) begin st <= DIV; len <= 17'd0; div <= 16'hffff; end end
			S_F7: if (b == 8'hf7) begin r <= r + 19'd2; st <= RD; ret <= SONG2; end
			      else begin r <= r + 19'd1; st <= RD; if (r - songp > 19'd65530) begin st <= DIV; len <= 17'd0; div <= 16'hffff; end end
			DIV: begin                                                               // words = bytes / 3, rounded up
				item <= 9'd0;
				if (div == 16'hffff) begin r <= 19'h48004; st <= RD; ret <= MCHK; phase <= 2'd2; end
				else if (left == 17'd0) begin
					if (18'h10000 - div >= floor_) begin haves <= 1'b1; at <= 18'h10000 - div; phase <= 2'd1; item <= 9'h1ff; st <= SEL; end
					else div <= 16'hffff;
				end else begin div <= div + 16'd1; left <= left > 17'd3 ? left - 17'd3 : 17'd0; end
			end
			// multis: names must be text, channels below 16
			MCHK: begin
				st <= RD; r <= r + 19'd1;
				if (r[7:0] < 8'd14 ? (b < 8'd32 || b > 8'd126) : (b > 8'd15)) begin hw <= 4'd0; st <= HEAD; end
				else if (r[7:0] == 8'd13) r <= {r[18:8], 8'd64};
				else if (r[7:0] == 8'd79) begin
					r <= {r[18:8] + 11'd1, 8'd4};
					if (r[14:8] == 7'd127) begin st <= MCHK2; end
				end
			end
			MCHK2: begin
				mat <= at - 18'd11008; d <= at - 18'd11008; item <= 9'd0; hw <= 4'd0;
				if (at >= floor_ + 18'd11008) begin havem <= 1'b1; st <= SEL; end else st <= HEAD;
			end
			HEAD: if (hw == 4'd9) begin st <= IDLE; done <= 1'b1; end else begin d <= 18'(hw); bp <= 2'd0; st <= HEADW; end
			HEADW: begin wd <= bp == 2'd0 ? hv[23:16] : bp == 2'd1 ? hv[15:8] : hv[7:0]; ret <= HEADW; st <= WR; if (bp == 2'd2) begin hw <= hw + 4'd1; ret <= HEAD; end end
			FAIL: st <= IDLE;
			default: st <= IDLE;
		endcase
		if (reset) begin st <= IDLE; rd_req <= 1'b0; end
	end
endmodule
