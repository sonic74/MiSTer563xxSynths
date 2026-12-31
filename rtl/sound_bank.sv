// Personal sounds, bank U: a 64 KB .syx file mounted by MiSTer (OSD "My sound bank", remembered), one single dump per 512 byte block:
//   F0 00 20 33 01 00 10 01 <slot> <256 data bytes> <checksum> F7, rest 0. An unused block is all zero.
// The file is used only if it has exactly this size and contains nothing else, so no other file can be damaged.
// The card is written only on a save request, one block, and not at all if the block has this content already.
// Every saved block is read back and compared. The sounds are copied to DDR3 for virus_host (program numbers from 1280).
// The multi bank is a second one of these: multi dumps (type 11), name at byte 4, other place in DDR3.
module sound_bank #(parameter logic [7:0] DTYPE = 8'h10, parameter logic [8:0] NM = 9'd247, parameter logic [17:0] BASE = 18'h38000, parameter logic [7:0] STRIDE = 8'd128) (
	input  logic        clk, reset,          // power on only: must survive a reset of the synthesizer
	// edit buffer, written by virus_host: sound as loaded + controllers
	input  logic        eb_wr,
	input  logic [7:0]  eb_addr, eb_data,
	input  logic [7:0]  eb_raddr,            // read port, not while copying
	output logic [7:0]  eb_q,
	// save request, only while !busy; the edit buffer must not change until copied
	input  logic        save,
	input  logic        save_new,            // 1 = next free slot, 0 = save_slot
	input  logic [6:0]  save_slot,
	output logic        busy, copied,
	output logic        done,                // pulse, see result
	output logic [2:0]  result,              // 0 saved, 1 no file, 2 wrong file, 3 read only, 4 full, 5 write error
	output logic        done_new,
	output logic [6:0]  slot,
	output logic [15:0] digits,              // number appended to the name of a new sound
	output logic [7:0]  count,               // 0..128
	output logic        file_ok, file_bad,   // pulses after a file was selected
	// DDR3 byte writes
	output logic        mem_wr,
	output logic [19:0] mem_addr,
	output logic [7:0]  mem_data,
	input  logic        mem_wait,
	// MiSTer block device
	input  logic        img_mounted, img_readonly,
	input  logic [63:0] img_size,
	output logic [31:0] sd_lba,
	output logic        sd_rd, sd_wr,
	input  logic        sd_ack,
	input  logic [8:0]  sd_buff_addr,
	input  logic [7:0]  sd_buff_dout,
	output logic [7:0]  sd_buff_din,
	input  logic        sd_buff_wr
);
	typedef enum logic [3:0] { IDLE, COPY, COPY2, SDREQ, SDRUN, CHECK, MEM, MEM2, NEXT, FIN } state_t;
	state_t state;
	enum logic [1:0] { LOAD, WRITE, VERIFY, COMPARE } op;

	(* ramstyle = "M10K" *) logic [7:0] ebuf [256];
	(* ramstyle = "M10K, no_rw_check" *) logic [7:0] sbuf [256];
	logic [8:0] n;                           // copy counter
	logic       isnew; logic [7:0] cp;
	logic [7:0] eq, sq, s_ra, s_wa, s_wd; logic s_we;
	// the number becomes part of the name in the edit buffer as well, for the next save
	wire nm_wr = (state == COPY2) && isnew && (n >= NM) && (n <= NM + 9'd2);
	always_ff @(posedge clk) begin if (eb_wr | nm_wr) ebuf[nm_wr ? n[7:0] : eb_addr] <= nm_wr ? cp : eb_data; eq <= ebuf[(state == COPY || state == COPY2) ? n[7:0] : eb_raddr]; end
	assign eb_q = eq;
	always_ff @(posedge clk) begin if (s_we) sbuf[s_wa] <= s_wd; sq <= sbuf[s_ra]; end

	// block contents at the current address
	logic [8:0] aq; logic [6:0] sum; logic [7:0] blk; logic is_data;
	always_ff @(posedge clk) aq <= sd_buff_addr;
	always_comb begin
		is_data = (aq >= 9'd9) && (aq < 9'd265);
		case (aq)
			9'd0: blk = 8'hf0; 9'd2: blk = 8'h20; 9'd3: blk = 8'h33; 9'd4: blk = 8'h01; 9'd6: blk = DTYPE; 9'd7: blk = 8'h01;
			9'd8: blk = {1'b0, slot}; 9'd265: blk = {1'b0, sum}; 9'd266: blk = 8'hf7;
			default: blk = is_data ? sq : 8'h00;
		endcase
	end
	assign sd_buff_din = blk;
	assign sd_lba = {25'd0, slot};
	assign s_ra = (state == MEM || state == MEM2) ? n[7:0] : 8'(sd_buff_addr - 9'd9);

	logic        mnt_pend, mnt_ok, mnt_ro, mnt_none, have, bad, ro;
	logic        zero, good, ack_q; logic [9:0] got; logic [27:0] tmr;
	logic [3:0]  d1, d0; logic [6:0] r100;
	always_comb begin
		r100 = (slot >= 7'd100) ? slot - 7'd100 : slot;
		d1 = 4'd0; for (int i = 1; i < 10; i++) if (r100 >= 7'(i * 10)) d1 = 4'(i);
		d0 = 4'(r100 - d1 * 7'd10);
	end
	assign digits = {4'h3, d1, 4'h3, d0};
	assign busy = (state != IDLE) || mnt_pend;
	assign cp = (isnew && n == NM) ? 8'h20 : (isnew && n == NM + 9'd1) ? digits[15:8] : (isnew && n == NM + 9'd2) ? digits[7:0] : {1'b0, eq[6:0]};
	wire [6:0] w3; wire [1:0] b3; logic [6:0] mw; logic [1:0] mb;
	assign w3 = mw; assign b3 = mb;

	always_ff @(posedge clk) begin
		s_we <= 1'b0; mem_wr <= 1'b0; file_ok <= 1'b0; file_bad <= 1'b0; done <= 1'b0; copied <= 1'b0; ack_q <= sd_ack;
		if (img_mounted) begin
			mnt_pend <= 1'b1; mnt_ro <= img_readonly; mnt_ok <= (img_size == 64'd65536); mnt_none <= (img_size == 64'd0);
		end
		case (state)
			IDLE: if (mnt_pend) begin
					if (!img_mounted) mnt_pend <= 1'b0;
					count <= 8'd0; have <= mnt_ok; bad <= !mnt_ok && !mnt_none; ro <= mnt_ro; slot <= 7'd0; op <= LOAD;
					if (mnt_ok) state <= SDREQ; else if (!mnt_none) file_bad <= 1'b1;
				end else if (save) begin
					isnew <= save_new; slot <= save_new ? count[6:0] : save_slot; n <= 9'd0; sum <= 7'(DTYPE + 8'd1); op <= save_new ? WRITE : COMPARE;
					result <= bad ? 3'd2 : !have ? 3'd1 : ro ? 3'd3 : 3'd4;
					if (bad || !have || ro || (save_new && count[7])) begin copied <= 1'b1; state <= FIN; end
					else state <= COPY;
				end
			// edit buffer -> block buffer
			COPY: state <= COPY2;
			COPY2: begin
				s_we <= 1'b1; s_wa <= n[7:0]; s_wd <= cp; sum <= sum + cp[6:0]; n <= n + 9'd1; state <= COPY;
				if (n == 9'd255) begin sum <= sum + cp[6:0] + slot; copied <= 1'b1; state <= SDREQ; end
			end
			SDREQ: if (!sd_ack && !ack_q) begin
				sd_rd <= (op != WRITE); sd_wr <= (op == WRITE); zero <= 1'b1; good <= 1'b1; got <= 10'd0; tmr <= '1; state <= SDRUN; end
			SDRUN: begin
				if (sd_ack) begin sd_rd <= 1'b0; sd_wr <= 1'b0; end
				if (sd_ack && sd_buff_wr && op != WRITE) begin
					got <= got + 10'd1;
					if (sd_buff_dout != 8'd0) zero <= 1'b0;
					if (op != LOAD) begin if (sd_buff_dout != blk) good <= 1'b0; end
					else if (is_data) begin
						s_we <= 1'b1; s_wa <= 8'(aq - 9'd9); s_wd <= sd_buff_dout; if (sd_buff_dout[7]) good <= 1'b0;
					end else if (aq != 9'd5 && aq != 9'd7 && aq != 9'd8 && aq != 9'd265 && sd_buff_dout != blk) good <= 1'b0;   // device, bank, program, checksum: any
				end
				tmr <= tmr - 28'd1;
				if (ack_q && !sd_ack) state <= CHECK;
				else if (tmr == 28'd0) begin sd_rd <= 1'b0; sd_wr <= 1'b0; good <= 1'b0; got <= 10'd0; state <= CHECK; end
			end
			CHECK: begin
				n <= 9'd0; mw <= 7'd0; mb <= 2'd0;
				if (op == WRITE) begin
					if (tmr == 28'd0 || !good) begin result <= 3'd5; state <= FIN; end else begin op <= VERIFY; state <= SDREQ; end
				end else if (op == COMPARE) begin
					if (got != 10'd512) begin result <= 3'd5; state <= FIN; end
					else if (good) begin result <= 3'd0; state <= FIN; end              // unchanged
					else begin op <= WRITE; state <= SDREQ; end
				end else if (op == VERIFY) begin
					if (good && got == 10'd512) state <= MEM; else begin result <= 3'd5; state <= FIN; end
				end else if (got != 10'd512 || !(zero || good)) begin bad <= 1'b1; have <= 1'b0; count <= 8'd0; state <= IDLE; file_bad <= 1'b1; end
				else state <= MEM;
			end
			// block buffer -> DDR3, 3 bytes per 32 bit word, first one in bits 23..16
			MEM: state <= MEM2;
			MEM2: if (!mem_wait && !mem_wr) begin
				mem_wr <= 1'b1; mem_data <= n[8] ? 8'd0 : sq; mem_addr <= {BASE + 18'(slot * STRIDE) + 18'(w3), 2'd2 - b3};
				n <= n + 9'd1; if (mb == 2'd2) begin mb <= 2'd0; mw <= mw + 7'd1; end else mb <= mb + 2'd1;
				state <= (n == 9'd257) ? NEXT : MEM;
			end
			NEXT: begin
				if (op == LOAD) begin
					if (!zero) count <= {1'b0, slot} + 8'd1;
					slot <= slot + 7'd1; state <= (slot == 7'd127 || mnt_pend) ? IDLE : SDREQ; file_ok <= (slot == 7'd127);
				end else begin
					if (isnew) count <= {1'b0, slot} + 8'd1;
					result <= 3'd0; state <= FIN;
				end
			end
			FIN: begin done <= 1'b1; done_new <= isnew; state <= IDLE; end
			default: state <= IDLE;
		endcase
		if (reset) begin state <= IDLE; count <= 8'd0; have <= 1'b0; bad <= 1'b0; mnt_pend <= 1'b0; sd_rd <= 1'b0; sd_wr <= 1'b0; end
	end
endmodule
