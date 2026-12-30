// Micro-op description and instruction decoder (D stage). Included inside dsp56k_core.

typedef enum logic [4:0] {
	C_NONE, C_JMP, C_JCC, C_BT, C_RTS, C_RTI, C_DO, C_DOF, C_ENDDO, C_BRK, C_REP, C_WAIT, C_ANDI, C_ORI, C_BAD
} cls_t;

// value port 1 source
typedef enum logic [2:0] { V_RD, V_MX, V_MY, V_IMM, V_EAP } v1_t;
// value port 2 source
typedef enum logic [3:0] { W_MY, W_LA, W_LB, W_X0, W_Y0, W_Y1, W_A0, W_B0, W_LA0, W_LB0 } v2_t;
// ALU unit
typedef enum logic [2:0] { AU_ADD, AU_NEG, AU_ABS, AU_LOG, AU_SH, AU_TFR, AU_TST, AU_SLOW } au_t;
// ALU operand B (registered in X1)
typedef enum logic [2:0] { B_ZERO, B_X, B_Y, B_R, B_IMMZ, B_IMMS, B_ONE } bsel_t;
// slow ALU operation
typedef enum logic [4:0] {
	SL_ADDL, SL_ADDR, SL_SUBL, SL_SUBR, SL_ADC, SL_SBC, SL_MAX, SL_MAXM, SL_CMPM, SL_ASL, SL_ASR, SL_LSL, SL_LSR,
	SL_DIV, SL_NORM, SL_CMPU, SL_EXT, SL_EXTU, SL_DMAC, SL_INS
} sl_t;
// eap source
typedef enum logic [2:0] { P_EA, P_PCABS, P_ABS, P_SSH, P_EXT, P_PCEXT, P_PCR } psel_t;

typedef struct packed {
	logic [23:0] pc, ir, ext, abs;
	logic        len2, tag, pred, rep, replast;
	logic        fpred;        // fetch already continued at the jump target
	logic [1:0]  bh;           // branch history counter read for this instruction
	cls_t        cls;
	logic        jsr, early, stk, ser;
	logic [3:0]  cc;
	logic        want;
	// AGU
	logic [2:0]  r0, r1;
	logic [1:0]  ea0;          // 0 abs, 1 R, 2 updated R
	logic [1:0]  o0;           // offset: 0 one, 1 N, 2 abs (displacement)
	logic        o1;           // offset: 0 one, 1 N
	logic        sub0, sub1, upd0, upd1, xy;
	psel_t       psel;
	logic        need0, need1;  // AGU reads R/M (and N if selected) of r0 / r1
	logic [23:0] wm;            // R/N/M registers written at commit (filled in A)
	// memory
	logic        rdx, rdy, rdp, stx, sty, stp, ysel2;
	logic        ioe, iord, iowr, iosp;
	logic [6:0]  ioa;
	// moves
	v1_t         v1;
	logic [5:0]  s1;
	logic        side;
	logic [1:0]  bop;          // 0 none, 1 clr, 2 set, 3 chg
	logic        btc;          // bit test result to C
	logic        w1;
	logic [5:0]  w1i;
	v2_t         v2;
	logic        v2act;        // port 2 value is used (limit flag)
	logic        w2;
	logic [5:0]  w2i;
	// ALU
	au_t         au;
	sl_t         sl;
	logic        d;
	logic        awe;
	logic        acond, ccond; // ALU write / CCR update conditional on cc
	logic [1:0]  fl;           // 0 none, 1 arithmetic, 2 logic
	logic        setc;
	logic        ause, mul, sub, rnd, bo;
	logic [2:0]  fn;           // LOG: 0 and 1 or 2 eor 3 not, SH: 0 asr 1 asl 2 lsr 3 lsl 4 ror 5 rol
	logic [1:0]  m1;           // x0 x1 y0 y1
	logic [2:0]  m2;           // x0 x1 y0 y1 imm
	logic        u1, u2;
	bsel_t       bs;
	logic [1:0]  br;           // register for B_R
	logic [3:0]  xuse;         // X1 stage uses x0 x1 y0 y1
	logic        tccr;         // Tcc with R transfer
	logic        bad;
	logic        slowv;        // V_RD source needs an extra cycle
} uop_t;

function automatic uop_t dec_mmmrrr(input uop_t i, input logic [2:0] mmm, input logic [2:0] rrr, input logic [23:0] ext);
	uop_t u;
	u = i;
	u.r0 = rrr;
	u.ea0 = 2'd1; u.o0 = 2'd0; u.sub0 = 1'b0; u.upd0 = 1'b0;
	u.need0 = (mmm != 3'd6);
	case (mmm)
		3'd0: begin u.upd0 = 1'b1; u.o0 = 2'd1; u.sub0 = 1'b1; end
		3'd1: begin u.upd0 = 1'b1; u.o0 = 2'd1; end
		3'd2: begin u.upd0 = 1'b1; u.sub0 = 1'b1; end
		3'd3: begin u.upd0 = 1'b1; end
		3'd4: ;
		3'd5: begin u.ea0 = 2'd2; u.o0 = 2'd1; end
		3'd6: begin u.ea0 = 2'd0; u.abs = ext; end
		default: begin u.ea0 = 2'd2; u.upd0 = 1'b1; u.sub0 = 1'b1; end
	endcase
	dec_mmmrrr = u;
endfunction

function automatic logic [23:0] wmask6(input logic [5:0] id);
	wmask6 = 24'd0;
	if (id[5:3] == 3'b010) wmask6[{2'b00, id[2:0]}] = 1'b1;
	if (id[5:3] == 3'b011) wmask6[{2'b01, id[2:0]}] = 1'b1;
	if (id[5:3] == 3'b100) wmask6[{2'b10, id[2:0]}] = 1'b1;
endfunction

// registers whose modification needs a pipeline restart (loop state, stack, SR, VBA)
function automatic logic ser6(input logic [5:0] id);
	ser6 = (id[5:3] == 3'b111) || (id == 6'h31) || (id == 6'h30);
endfunction
function automatic logic stk6(input logic [5:0] id);
	stk6 = (id == 6'h3b) || (id == 6'h3c) || (id == 6'h3d);
endfunction

// multiplier operand pairs {m1, m2} (0 x0, 1 x1, 2 y0, 3 y1)
function automatic logic [3:0] mpair(input logic [3:0] q);
	case (q)
		4'h0: mpair = {2'd0, 2'd0};  4'h1: mpair = {2'd2, 2'd2};
		4'h2: mpair = {2'd1, 2'd0};  4'h3: mpair = {2'd3, 2'd2};
		4'h4: mpair = {2'd0, 2'd3};  4'h5: mpair = {2'd2, 2'd0};
		4'h6: mpair = {2'd1, 2'd2};  4'h7: mpair = {2'd3, 2'd1};
		4'h8: mpair = {2'd1, 2'd1};  4'h9: mpair = {2'd3, 2'd3};
		4'ha: mpair = {2'd0, 2'd1};  4'hb: mpair = {2'd2, 2'd3};
		4'hc: mpair = {2'd3, 2'd0};  4'hd: mpair = {2'd0, 2'd2};
		4'he: mpair = {2'd2, 2'd1};  default: mpair = {2'd1, 2'd3};
	endcase
endfunction

// ALU operation from the low byte of a parallel instruction
function automatic uop_t dec_alu(input uop_t i, input logic [7:0] op);
	uop_t u;
	logic [2:0] j;
	u = i;
	j = op[6:4];
	u.d = op[3];
	if (op[7]) begin
		u.au = AU_ADD; u.mul = 1'b1; u.awe = 1'b1; u.fl = 2'd1;
		{u.m1, u.m2[1:0]} = mpair({1'b0, op[6:4]});
		u.sub = op[2]; u.ause = op[1]; u.rnd = op[0];
	end else if (op != 8'd0) begin
		// default operand B from JJJ
		case (j)
			3'd0, 3'd1: u.bo = 1'b1;
			3'd2: u.bs = B_X;
			3'd3: u.bs = B_Y;
			3'd4: begin u.bs = B_R; u.br = 2'd0; end
			3'd5: begin u.bs = B_R; u.br = 2'd2; end
			3'd6: begin u.bs = B_R; u.br = 2'd1; end
			default: begin u.bs = B_R; u.br = 2'd3; end
		endcase
		case (op[2:0])
			3'b000: if (j != 3'd0) begin u.au = AU_ADD; u.ause = 1'b1; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
			3'b100: if (j != 3'd0) begin u.au = AU_ADD; u.ause = 1'b1; u.sub = 1'b1; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
			3'b001: case (j)
				3'd1: begin u.au = AU_ADD; u.ause = 1'b1; u.rnd = 1'b1; u.bo = 1'b0; u.bs = B_ZERO; u.awe = 1'b1; u.fl = 2'd1; end
				3'd2, 3'd3: begin u.au = AU_SLOW; u.sl = SL_ADC; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
				default: begin u.au = AU_TFR; u.awe = 1'b1; end
			endcase
			3'b010: case (j)
				3'd0: begin u.au = AU_SLOW; u.sl = SL_ADDR; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
				3'd1: begin u.au = AU_SLOW; u.sl = SL_ADDL; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
				3'd2: begin u.au = AU_SH; u.fn = 3'd0; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; u.bs = B_ZERO; end
				3'd3: begin u.au = AU_SH; u.fn = 3'd1; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; u.bs = B_ZERO; end
				default: begin u.au = AU_LOG; u.fn = 3'd1; u.awe = 1'b1; u.fl = 2'd2; end
			endcase
			3'b011: case (j)
				3'd0: begin u.au = AU_TST; u.fl = 2'd1; end
				3'd1: begin u.au = AU_TFR; u.bo = 1'b0; u.bs = B_ZERO; u.awe = 1'b1; u.fl = 2'd1; end
				3'd2: begin u.au = AU_SH; u.fn = 3'd2; u.awe = 1'b1; u.fl = 2'd2; u.setc = 1'b1; u.bs = B_ZERO; end
				3'd3: begin u.au = AU_SH; u.fn = 3'd3; u.awe = 1'b1; u.fl = 2'd2; u.setc = 1'b1; u.bs = B_ZERO; end
				default: begin u.au = AU_LOG; u.fn = 3'd2; u.awe = 1'b1; u.fl = 2'd2; end
			endcase
			3'b101: case (j)
				3'd1: begin u.au = AU_SLOW; u.sl = op[3] ? SL_MAX : SL_MAXM; u.d = 1'b1; u.awe = 1'b1; u.setc = 1'b1; end
				3'd2, 3'd3: begin u.au = AU_SLOW; u.sl = SL_SBC; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
				default: begin u.au = AU_ADD; u.ause = 1'b1; u.sub = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
			endcase
			3'b110: case (j)
				3'd0: begin u.au = AU_SLOW; u.sl = SL_SUBR; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
				3'd1: begin u.au = AU_SLOW; u.sl = SL_SUBL; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
				3'd2: begin u.au = AU_ABS; u.awe = 1'b1; u.fl = 2'd1; u.bs = B_ZERO; end
				3'd3: begin u.au = AU_NEG; u.awe = 1'b1; u.fl = 2'd1; u.bs = B_ZERO; end
				default: begin u.au = AU_LOG; u.fn = 3'd0; u.awe = 1'b1; u.fl = 2'd2; end
			endcase
			default: case (j)
				3'd1: begin u.au = AU_LOG; u.fn = 3'd3; u.awe = 1'b1; u.fl = 2'd2; end
				3'd2: begin u.au = AU_SH; u.fn = 3'd4; u.awe = 1'b1; u.fl = 2'd2; u.setc = 1'b1; u.bs = B_ZERO; end
				3'd3: begin u.au = AU_SH; u.fn = 3'd5; u.awe = 1'b1; u.fl = 2'd2; u.setc = 1'b1; u.bs = B_ZERO; end
				default: begin u.au = AU_SLOW; u.sl = SL_CMPM; u.fl = 2'd1; u.setc = 1'b1; end
			endcase
		endcase
	end
	dec_alu = u;
endfunction

function automatic logic is_par(input logic [23:0] ir);
	is_par = (|ir[23:20]) || ({ir[23:17], ir[14]} == 8'b0000100_0);
endfunction

// instruction length only (needed for the queue handshake)
function automatic logic is_len2(input logic [23:0] ir, input np_op_t op);
	logic abs6;
	abs6 = (ir[13:11] == 3'b110);
	if (is_par(ir)) begin
		if (ir[23]) is_len2 = 1'b0;
		else if (ir[22]) is_len2 = ir[14] && abs6;
		else if (ir[21]) is_len2 = 1'b0;
		else is_len2 = abs6;
	end else is_len2 = np_len2(op, ir);
endfunction

function automatic uop_t decode(input logic [23:0] ir, input logic [23:0] ext, input logic [23:0] pc, input logic len2, input np_op_t op);
	uop_t u;
	logic imm6;
	logic [5:0] ff;
	u = '0;
	u.pc = pc; u.ir = ir; u.ext = ext; u.abs = 24'd0;
	imm6 = (ir[13:8] == 6'b110100);
	ff = 6'd0;

	if (is_par(ir)) begin
		u = dec_alu(u, ir[7:0]);
		casez (ir[23:8])
			16'b1???????????????: begin // XY
				u.xy = 1'b1;
				u.r0 = ir[10:8]; u.r1 = {!ir[10], ir[14:13]};
				u.ea0 = 2'd1;
				u.upd0 = (ir[12:11] != 2'd0); u.o0 = {1'b0, ir[12:11] == 2'd1}; u.sub0 = (ir[12:11] == 2'd2);
				u.upd1 = (ir[21:20] != 2'd0); u.o1 = (ir[21:20] == 2'd1); u.sub1 = (ir[21:20] == 2'd2);
				u.need0 = 1'b1; u.need1 = 1'b1;
				ff = ir[19] ? {5'b00111, ir[18]} : {5'b00010, ir[18]};
				if (ir[15]) begin u.rdx = 1'b1; u.v1 = V_MX; u.w1 = 1'b1; u.w1i = ff; end
				else begin u.stx = 1'b1; u.v1 = V_RD; u.s1 = ff; u.side = 1'b1; end
				if (ir[22]) begin u.rdy = 1'b1; u.v2 = W_MY; u.w2 = 1'b1; u.w2i = ir[17] ? {5'b00111, ir[16]} : {5'b00011, ir[16]}; end
				else begin
					u.sty = 1'b1; u.ysel2 = 1'b1; u.v2act = 1'b1;
					case (ir[17:16]) 2'd0: u.v2 = W_Y0; 2'd1: u.v2 = W_Y1; 2'd2: u.v2 = W_LA; default: u.v2 = W_LB; endcase
				end
			end
			16'b0100?0??????????: begin // L
				if (ir[14]) u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); else u.abs = {18'd0, ir[13:8]};
				if (ir[15]) begin
					u.rdx = 1'b1; u.rdy = 1'b1; u.v1 = V_MX; u.v2 = W_MY; u.w1 = 1'b1; u.w2 = 1'b1;
					case ({ir[19], ir[17:16]})
						3'd0: begin u.w1i = 6'h0c; u.w2i = 6'h08; end
						3'd1: begin u.w1i = 6'h0d; u.w2i = 6'h09; end
						3'd2: begin u.w1i = 6'h05; u.w2i = 6'h04; end
						3'd3: begin u.w1i = 6'h07; u.w2i = 6'h06; end
						3'd4: begin u.w1i = 6'h0e; u.w2i = 6'h08; end
						3'd5: begin u.w1i = 6'h0f; u.w2i = 6'h09; end
						3'd6: begin u.w1i = 6'h0e; u.w2i = 6'h0f; end
						default: begin u.w1i = 6'h0f; u.w2i = 6'h0e; end
					endcase
				end else begin
					u.stx = 1'b1; u.sty = 1'b1; u.ysel2 = 1'b1; u.v1 = V_RD; u.side = 1'b1; u.v2act = 1'b1;
					case ({ir[19], ir[17:16]})
						3'd0: begin u.s1 = 6'h0c; u.v2 = W_A0; end
						3'd1: begin u.s1 = 6'h0d; u.v2 = W_B0; end
						3'd2: begin u.s1 = 6'h05; u.v2 = W_X0; end
						3'd3: begin u.s1 = 6'h07; u.v2 = W_Y0; end
						3'd4: begin u.s1 = 6'h0e; u.v2 = W_LA0; end
						3'd5: begin u.s1 = 6'h0f; u.v2 = W_LB0; end
						3'd6: begin u.s1 = 6'h0e; u.v2 = W_LB; end
						default: begin u.s1 = 6'h0f; u.v2 = W_LA; end
					endcase
				end
			end
			16'b01??????????????: begin // X or Y
				ff = {1'b0, ir[21:20], ir[18:16]};
				if (ir[14]) u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); else u.abs = {18'd0, ir[13:8]};
				if (ir[15]) begin
					u.w1 = 1'b1; u.w1i = ff;
					if (ir[14] && imm6) u.v1 = V_IMM;
					else if (ir[19]) begin u.rdy = 1'b1; u.v1 = V_MY; end
					else begin u.rdx = 1'b1; u.v1 = V_MX; end
				end else begin
					u.v1 = V_RD; u.s1 = ff; u.side = 1'b1; u.stx = !ir[19]; u.sty = ir[19];
				end
			end
			16'b0001????????????: begin // XR / YR
				u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext);
				u.w2 = 1'b1; u.v2act = 1'b1;
				if (!ir[14]) begin
					ff = ir[19] ? {5'b00111, ir[18]} : {5'b00010, ir[18]};
					u.v2 = ir[17] ? W_LB : W_LA; u.w2i = {5'b00011, ir[16]};
				end else begin
					ff = ir[17] ? {5'b00111, ir[16]} : {5'b00011, ir[16]};
					u.v2 = ir[19] ? W_LB : W_LA; u.w2i = {5'b00010, ir[18]};
				end
				if (ir[15]) begin
					u.w1 = 1'b1; u.w1i = ff;
					if (imm6) u.v1 = V_IMM;
					else if (ir[14]) begin u.rdy = 1'b1; u.v1 = V_MY; end
					else begin u.rdx = 1'b1; u.v1 = V_MX; end
				end else begin
					u.v1 = V_RD; u.s1 = ff; u.side = 1'b1; u.stx = !ir[14]; u.sty = ir[14];
				end
			end
			16'b0000????????????: begin // A -> X:ea, X0 -> A  /  A -> Y:ea, Y0 -> A
				u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext);
				u.v1 = V_RD; u.s1 = {5'b00111, ir[16]}; u.side = 1'b1; u.stx = !ir[15]; u.sty = ir[15];
				u.w2 = 1'b1; u.w2i = {5'b00111, ir[16]}; u.v2 = ir[15] ? W_Y0 : W_X0;
			end
			16'b0010000000000000: ;
			16'b001000000010????: begin u.acond = 1'b1; u.cc = ir[11:8]; u.fl = 2'd0; u.setc = 1'b0; end           // IFcc
			16'b001000000011????: begin u.acond = 1'b1; u.ccond = 1'b1; u.cc = ir[11:8]; end                       // IFcc.U
			16'b00100000010?????: begin // address register update
				u.r0 = ir[10:8]; u.ea0 = 2'd1; u.upd0 = 1'b1; u.o0 = {1'b0, !ir[12]}; u.sub0 = !ir[11];
				u.need0 = 1'b1;
			end
			16'b001000??????????: begin // register to register
				u.v1 = V_RD; u.s1 = {1'b0, ir[17:13]}; u.side = 1'b1; u.w1 = 1'b1; u.w1i = {1'b0, ir[12:8]};
			end
			default: begin // short immediate
				u.v1 = V_IMM; u.w1 = 1'b1; u.w1i = {1'b0, ir[20:16]};
				u.abs = (ir[20:18] == 3'b001 || ir[20:17] == 4'b0111) ? {ir[15:8], 16'd0} : {16'd0, ir[15:8]};
			end
		endcase
	end else begin
		u.len2 = 1'b0;
		case (op)
			OP_NOP, OP_ILLEGAL, OP_TRAP, OP_DEBUG, OP_PFREE, OP_PFLUSHUN, OP_TRAPCC, OP_DEBUGCC, OP_RESET: ;
			OP_PLOCK, OP_PUNLOCK: u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext);

			OP_JMP_XXX, OP_JSR_XXX: begin
				u.cls = C_JMP; u.jsr = (op == OP_JSR_XXX); u.psel = P_ABS; u.abs = {12'd0, ir[11:0]}; u.early = 1'b1; end
			OP_JMP_EA, OP_JSR_EA: begin
				u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); u.cls = C_JMP; u.jsr = (op == OP_JSR_EA); u.psel = P_EA; u.early = 1'b1; end
			OP_JCC_XXX, OP_JSCC_XXX: begin
				u.cls = C_JCC; u.cc = ir[15:12]; u.jsr = (op == OP_JSCC_XXX); u.psel = P_ABS; u.abs = {12'd0, ir[11:0]}; end
			OP_JCC_EA, OP_JSCC_EA: begin
				u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); u.cls = C_JCC; u.cc = ir[3:0]; u.jsr = (op == OP_JSCC_EA); u.psel = P_EA; end
			OP_BRA_XXXX, OP_BSR_XXXX: begin u.cls = C_JMP; u.jsr = (op == OP_BSR_XXXX); u.psel = P_PCEXT; u.early = 1'b1; end
			OP_BRA_XXX, OP_BSR_XXX: begin
				u.cls = C_JMP; u.jsr = (op == OP_BSR_XXX); u.psel = P_PCABS; u.abs = {{15{ir[9]}}, ir[9:6], ir[4:0]}; u.early = 1'b1; end
			OP_BRA_RN, OP_BSR_RN: begin
				u.cls = C_JMP; u.jsr = (op == OP_BSR_RN); u.psel = P_PCR; u.r0 = ir[10:8]; u.need0 = 1'b1; u.early = 1'b1; end
			OP_BCC_XXXX, OP_BSCC_XXXX: begin u.cls = C_JCC; u.cc = ir[3:0]; u.jsr = (op == OP_BSCC_XXXX); u.psel = P_PCEXT; end
			OP_BCC_XXX, OP_BSCC_XXX: begin
				u.cls = C_JCC; u.cc = ir[15:12]; u.jsr = (op == OP_BSCC_XXX); u.psel = P_PCABS; u.abs = {{15{ir[9]}}, ir[9:6], ir[4:0]}; end
			OP_BCC_RN, OP_BSCC_RN: begin
				u.cls = C_JCC; u.cc = ir[3:0]; u.jsr = (op == OP_BSCC_RN); u.psel = P_PCR; u.r0 = ir[10:8]; u.need0 = 1'b1; end
			OP_RTS: begin u.cls = C_RTS; u.psel = P_SSH; u.early = 1'b1; end
			OP_RTI: u.cls = C_RTI;

			OP_JCLR_EA, OP_JSET_EA, OP_JSCLR_EA, OP_JSSET_EA, OP_BRCLR_EA, OP_BRSET_EA, OP_BSCLR_EA, OP_BSSET_EA,
			OP_JCLR_AA, OP_JSET_AA, OP_JSCLR_AA, OP_JSSET_AA, OP_BRCLR_AA, OP_BRSET_AA, OP_BSCLR_AA, OP_BSSET_AA,
			OP_JCLR_PP, OP_JSET_PP, OP_JSCLR_PP, OP_JSSET_PP, OP_BRCLR_PP, OP_BRSET_PP, OP_BSCLR_PP, OP_BSSET_PP,
			OP_JCLR_QQ, OP_JSET_QQ, OP_JSCLR_QQ, OP_JSSET_QQ, OP_BRCLR_QQ, OP_BRSET_QQ, OP_BSCLR_QQ, OP_BSSET_QQ,
			OP_JCLR_S, OP_JSET_S, OP_JSCLR_S, OP_JSSET_S, OP_BRCLR_S, OP_BRSET_S, OP_BSCLR_S, OP_BSSET_S: begin
				u.cls = C_BT; u.want = ir[5];
				case (op)
					OP_JSCLR_EA, OP_JSSET_EA, OP_BSCLR_EA, OP_BSSET_EA, OP_JSCLR_AA, OP_JSSET_AA, OP_BSCLR_AA, OP_BSSET_AA,
					OP_JSCLR_PP, OP_JSSET_PP, OP_BSCLR_PP, OP_BSSET_PP, OP_JSCLR_QQ, OP_JSSET_QQ, OP_BSCLR_QQ, OP_BSSET_QQ,
					OP_JSCLR_S, OP_JSSET_S, OP_BSCLR_S, OP_BSSET_S: u.jsr = 1'b1;
					default: ;
				endcase
				case (op)
					OP_BRCLR_EA, OP_BRSET_EA, OP_BSCLR_EA, OP_BSSET_EA, OP_BRCLR_AA, OP_BRSET_AA, OP_BSCLR_AA, OP_BSSET_AA,
					OP_BRCLR_PP, OP_BRSET_PP, OP_BSCLR_PP, OP_BSSET_PP, OP_BRCLR_QQ, OP_BRSET_QQ, OP_BSCLR_QQ, OP_BSSET_QQ,
					OP_BRCLR_S, OP_BRSET_S, OP_BSCLR_S, OP_BSSET_S: u.psel = P_PCEXT;
					default: u.psel = P_EXT;
				endcase
				case (op)
					OP_JCLR_EA, OP_JSET_EA, OP_JSCLR_EA, OP_JSSET_EA, OP_BRCLR_EA, OP_BRSET_EA, OP_BSCLR_EA, OP_BSSET_EA: begin
						u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); u.rdx = !ir[6]; u.rdy = ir[6]; u.v1 = ir[6] ? V_MY : V_MX; end
					OP_JCLR_AA, OP_JSET_AA, OP_JSCLR_AA, OP_JSSET_AA, OP_BRCLR_AA, OP_BRSET_AA, OP_BSCLR_AA, OP_BSSET_AA: begin
						u.abs = {18'd0, ir[13:8]}; u.rdx = !ir[6]; u.rdy = ir[6]; u.v1 = ir[6] ? V_MY : V_MX; end
					OP_JCLR_PP, OP_JSET_PP, OP_JSCLR_PP, OP_JSSET_PP, OP_BRCLR_PP, OP_BRSET_PP, OP_BSCLR_PP, OP_BSSET_PP: begin
						u.ioe = 1'b1; u.iord = 1'b1; u.iosp = ir[6]; u.ioa = {1'b1, ir[13:8]}; u.v1 = V_MX; end
					OP_JCLR_QQ, OP_JSET_QQ, OP_JSCLR_QQ, OP_JSSET_QQ, OP_BRCLR_QQ, OP_BRSET_QQ, OP_BSCLR_QQ, OP_BSSET_QQ: begin
						u.ioe = 1'b1; u.iord = 1'b1; u.iosp = ir[6]; u.ioa = {1'b0, ir[13:8]}; u.v1 = V_MX; end
					default: begin u.v1 = V_RD; u.s1 = ir[13:8]; u.side = 1'b1; end
				endcase
			end

			OP_BCLR_EA, OP_BSET_EA, OP_BCHG_EA, OP_BTST_EA, OP_BCLR_AA, OP_BSET_AA, OP_BCHG_AA, OP_BTST_AA: begin
				if (ir[14]) u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); else u.abs = {18'd0, ir[13:8]};
				u.rdx = !ir[6]; u.rdy = ir[6]; u.v1 = ir[6] ? V_MY : V_MX; u.btc = 1'b1;
				u.bop = ir[16] ? (ir[5] ? 2'd0 : 2'd3) : (ir[5] ? 2'd2 : 2'd1);
				if (u.bop != 2'd0) begin u.stx = !ir[6]; u.sty = ir[6]; end
			end
			OP_BCLR_PP, OP_BSET_PP, OP_BCHG_PP, OP_BTST_PP, OP_BCLR_QQ, OP_BSET_QQ, OP_BCHG_QQ, OP_BTST_QQ: begin
				u.ioe = 1'b1; u.iord = 1'b1; u.iosp = ir[6]; u.v1 = V_MX; u.btc = 1'b1;
				case (op)
					OP_BCLR_PP, OP_BSET_PP, OP_BCHG_PP, OP_BTST_PP: u.ioa = {1'b1, ir[13:8]};
					default: u.ioa = {1'b0, ir[13:8]};
				endcase
				u.bop = (u.ioa[6] ? ir[16] : ir[14]) ? (ir[5] ? 2'd0 : 2'd3) : (ir[5] ? 2'd2 : 2'd1);
				u.iowr = (u.bop != 2'd0);
			end
			OP_BCLR_D, OP_BSET_D, OP_BCHG_D, OP_BTST_D: begin
				u.v1 = V_RD; u.s1 = ir[13:8]; u.btc = 1'b1;
				u.bop = ir[16] ? (ir[5] ? 2'd0 : 2'd3) : (ir[5] ? 2'd2 : 2'd1);
				if (u.bop != 2'd0) begin u.w1 = 1'b1; u.w1i = ir[13:8]; end
			end

			OP_ADD_XX, OP_SUB_XX, OP_CMP_XXS2, OP_ADD_XXXX, OP_SUB_XXXX, OP_CMP_XXXXS2: begin
				u.au = AU_ADD; u.ause = 1'b1; u.d = ir[3]; u.fl = 2'd1; u.setc = 1'b1; u.sub = ir[2]; u.awe = !ir[0];
				u.abs = ir[6] ? ext : {18'd0, ir[13:8]};
				u.bs = B_IMMS;                                                      // long immediate: signed (short ones are 0..63)
			end
			OP_AND_XX, OP_OR_XX, OP_EOR_XX, OP_AND_XXXX, OP_OR_XXXX, OP_EOR_XXXX: begin
				u.au = AU_LOG; u.d = ir[3]; u.fl = 2'd2; u.awe = 1'b1;
				u.fn = (ir[2:0] == 3'b110) ? 3'd0 : (ir[2:0] == 3'b010) ? 3'd1 : 3'd2;
				u.abs = ir[6] ? ext : {18'd0, ir[13:8]};
				u.bs = B_IMMZ;
			end
			OP_ANDI: begin u.cls = C_ANDI; u.ser = !ir[0]; end
			OP_ORI:  begin u.cls = C_ORI;  u.ser = !ir[0]; end
			OP_INC, OP_DEC: begin
				u.au = AU_ADD; u.ause = 1'b1; u.d = ir[0]; u.fl = 2'd1; u.setc = 1'b1; u.awe = 1'b1; u.bs = B_ONE; u.sub = (op == OP_DEC); end

			OP_ASL_II, OP_ASR_II, OP_ASL_S1S2D, OP_ASR_S1S2D: begin
				u.au = AU_SLOW; u.sl = (op == OP_ASL_II || op == OP_ASL_S1S2D) ? SL_ASL : SL_ASR;
				u.d = ir[0]; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
			OP_LSL_II, OP_LSR_II, OP_LSL_SD, OP_LSR_SD: begin
				u.au = AU_SLOW; u.sl = (op == OP_LSL_II || op == OP_LSL_SD) ? SL_LSL : SL_LSR;
				u.d = ir[0]; u.awe = 1'b1; u.fl = 2'd2; u.setc = 1'b1; end
			OP_EXTRACT_COS2, OP_EXTRACT_S1S2: begin u.au = AU_SLOW; u.sl = SL_EXT; u.d = ir[0]; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
			OP_EXTRACTU_COS2, OP_EXTRACTU_S1S2: begin u.au = AU_SLOW; u.sl = SL_EXTU; u.d = ir[0]; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
			OP_INSERT_COS2, OP_INSERT_S1S2: begin u.au = AU_SLOW; u.sl = SL_INS; u.d = ir[0]; u.awe = 1'b1; u.fl = 2'd1; u.setc = 1'b1; end
			OP_DIV: begin
				u.au = AU_SLOW; u.sl = SL_DIV; u.d = ir[3]; u.awe = 1'b1; u.setc = 1'b1; u.bs = B_R;
				u.br = {ir[4], ir[5]}; end
			OP_NORM: begin
				u.au = AU_SLOW; u.sl = SL_NORM; u.d = ir[3]; u.awe = 1'b1; u.fl = 2'd1; u.r0 = ir[10:8]; u.wm = wmask6({3'b010, ir[10:8]}); end
			OP_CMPU_S1S2: begin
				u.au = AU_SLOW; u.sl = SL_CMPU; u.d = ir[0]; u.setc = 1'b1; u.bs = B_R; u.br = {ir[1], ir[2]}; u.bo = (ir[3:1] == 3'd0); end

			OP_MPY_SD, OP_MPYR_SD, OP_MAC_S, OP_MACR_S: begin
				u.au = AU_ADD; u.mul = 1'b1; u.awe = 1'b1; u.fl = 2'd1; u.d = ir[3]; u.sub = ir[2]; u.ause = ir[1]; u.rnd = ir[0];
				case (ir[5:4]) 2'd0: u.m1 = 2'd3; 2'd1: u.m1 = 2'd0; 2'd2: u.m1 = 2'd2; default: u.m1 = 2'd1; endcase
				u.m2 = 3'd4; u.abs = 24'h800000 >> ir[12:8]; u.u2 = ir[1];
			end
			OP_MPYI, OP_MPYRI, OP_MACI_XXXX, OP_MACRI_XXXX: begin
				u.au = AU_ADD; u.mul = 1'b1; u.awe = 1'b1; u.fl = 2'd1; u.d = ir[3]; u.sub = ir[2]; u.ause = ir[1]; u.rnd = ir[0];
				u.m1 = {ir[4], ir[5]}; u.m2 = 3'd4; u.abs = ext;
			end
			OP_MPY_SU, OP_MACSU: begin
				u.au = AU_ADD; u.mul = 1'b1; u.awe = 1'b1; u.fl = 2'd1; u.d = ir[5]; u.sub = ir[4]; u.ause = (op == OP_MACSU);
				{u.m1, u.m2[1:0]} = mpair(ir[3:0]); u.u1 = ir[6]; u.u2 = 1'b1;
			end
			OP_DMAC: begin
				u.au = AU_SLOW; u.sl = SL_DMAC; u.mul = 1'b1; u.awe = 1'b1; u.fl = 2'd1; u.d = ir[5]; u.sub = ir[4];
				{u.m1, u.m2[1:0]} = mpair(ir[3:0]); u.u1 = ir[6]; u.u2 = ir[6] | ir[8];
			end

			OP_TCC_S1D1, OP_TCC_S1D1S2D2, OP_TCC_S2D2: begin
				u.acond = 1'b1; u.cc = ir[15:12];
				if (op != OP_TCC_S2D2) begin
					u.au = AU_TFR; u.awe = 1'b1; u.d = ir[3];
					if (!ir[6]) u.bo = 1'b1; else begin u.bs = B_R; u.br = {ir[4], ir[5]}; end
				end
				if (op != OP_TCC_S1D1) begin u.tccr = 1'b1; u.wm = wmask6({3'b010, ir[2:0]}); end
			end

			OP_MOVEX_RNXXXX, OP_MOVEY_RNXXXX, OP_MOVEX_RNXXX, OP_MOVEY_RNXXX: begin
				logic y, w; logic [5:0] id;
				y = (op == OP_MOVEY_RNXXXX || op == OP_MOVEY_RNXXX);
				if (op == OP_MOVEX_RNXXXX || op == OP_MOVEY_RNXXXX) begin w = ir[6]; id = ir[5:0]; u.abs = ext; end
				else begin w = ir[4]; id = {2'b00, ir[3:0]}; u.abs = {{17{ir[16]}}, ir[16:11], ir[6]}; end
				u.r0 = ir[10:8]; u.ea0 = 2'd2; u.o0 = 2'd2;
				u.need0 = 1'b1;
				if (w) begin u.rdx = !y; u.rdy = y; u.v1 = y ? V_MY : V_MX; u.w1 = 1'b1; u.w1i = id; end
				else begin u.stx = !y; u.sty = y; u.v1 = V_RD; u.s1 = id; u.side = 1'b1; end
			end
			OP_MOVEC_EA, OP_MOVEC_AA: begin
				if (ir[14]) u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); else u.abs = {18'd0, ir[13:8]};
				if (ir[15]) begin
					u.w1 = 1'b1; u.w1i = {1'b1, ir[4:0]};
					if (ir[14] && imm6) u.v1 = V_IMM;
					else begin u.rdx = !ir[6]; u.rdy = ir[6]; u.v1 = ir[6] ? V_MY : V_MX; end
				end else begin u.v1 = V_RD; u.s1 = {1'b1, ir[4:0]}; u.side = 1'b1; u.stx = !ir[6]; u.sty = ir[6]; end
			end
			OP_MOVEC_S1D2: begin
				u.v1 = V_RD; u.side = 1'b1; u.w1 = 1'b1;
				u.s1 = ir[15] ? ir[13:8] : {1'b1, ir[4:0]}; u.w1i = ir[15] ? {1'b1, ir[4:0]} : ir[13:8];
			end
			OP_MOVEC_XX: begin u.v1 = V_IMM; u.abs = {16'd0, ir[15:8]}; u.w1 = 1'b1; u.w1i = {1'b1, ir[4:0]}; end
			OP_MOVEM_EA, OP_MOVEM_AA: begin
				if (ir[14]) u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); else u.abs = {18'd0, ir[13:8]};
				if (ir[15]) begin u.rdp = 1'b1; u.v1 = V_MX; u.w1 = 1'b1; u.w1i = ir[5:0]; end
				else begin u.stp = 1'b1; u.v1 = V_RD; u.s1 = ir[5:0]; u.side = 1'b1; end
			end
			OP_MOVEP_SPP, OP_MOVEP_SXQQ, OP_MOVEP_SYQQ: begin
				u.ioe = 1'b1;
				u.iosp = (op == OP_MOVEP_SPP) ? ir[16] : (op == OP_MOVEP_SYQQ);
				u.ioa = (op == OP_MOVEP_SPP) ? {1'b1, ir[5:0]} : {1'b0, ir[6], ir[4:0]};
				if (ir[15]) begin u.iowr = 1'b1; u.v1 = V_RD; u.s1 = ir[13:8]; u.side = 1'b1; end
				else begin u.iord = 1'b1; u.v1 = V_MX; u.w1 = 1'b1; u.w1i = ir[13:8]; end
			end
			OP_MOVEP_PPEA, OP_MOVEP_XQQEA, OP_MOVEP_YQQEA: begin
				u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext);
				u.ioe = 1'b1;
				u.iosp = (op == OP_MOVEP_PPEA) ? ir[16] : (op == OP_MOVEP_YQQEA);
				u.ioa = {op == OP_MOVEP_PPEA, ir[5:0]};
				if (ir[15]) begin
					u.iowr = 1'b1;
					if (imm6) u.v1 = V_IMM;
					else begin u.rdx = !ir[6]; u.rdy = ir[6]; u.v1 = ir[6] ? V_MY : V_MX; end
				end else begin u.iord = 1'b1; u.v1 = V_MX; u.stx = !ir[6]; u.sty = ir[6]; end
			end
			OP_MOVEP_EAPP, OP_MOVEP_EAQQ: begin
				u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext);
				u.ioe = 1'b1;
				u.iosp = (op == OP_MOVEP_EAPP) ? ir[16] : ir[6];
				u.ioa = {op == OP_MOVEP_EAPP, ir[5:0]};
				if ((op == OP_MOVEP_EAPP) ? ir[15] : ir[14]) begin u.iowr = 1'b1; u.rdp = 1'b1; u.v1 = V_MX; end
				else begin u.iord = 1'b1; u.v1 = V_MX; u.stp = 1'b1; end
			end
			OP_LUA_EA: begin
				u.r0 = ir[10:8]; u.ea0 = 2'd2; u.o0 = {1'b0, !ir[12]}; u.sub0 = !ir[11];
				u.need0 = 1'b1;
				u.v1 = V_EAP; u.w1 = 1'b1; u.w1i = {1'b0, ir[4:0]};
			end
			OP_LUA_RN: begin
				u.r0 = ir[10:8]; u.ea0 = 2'd2; u.o0 = 2'd2; u.abs = {{17{ir[13]}}, ir[13:11], ir[7:4]};
				u.need0 = 1'b1;
				u.v1 = V_EAP; u.w1 = 1'b1; u.w1i = {2'b01, ir[3:0]};
			end
			OP_LRA_RN: begin u.psel = P_PCR; u.r0 = ir[10:8]; u.need0 = 1'b1; u.v1 = V_EAP; u.w1 = 1'b1; u.w1i = {1'b0, ir[4:0]}; end
			OP_LRA_XXXX: begin u.psel = P_PCEXT; u.v1 = V_EAP; u.w1 = 1'b1; u.w1i = {1'b0, ir[4:0]}; end

			OP_DO_EA, OP_DO_AA, OP_DO_XXX, OP_DO_S, OP_DOFOREVER,
			OP_DOR_EA, OP_DOR_AA, OP_DOR_XXX, OP_DOR_S, OP_DORFOREVER, OP_REP_EA, OP_REP_AA, OP_REP_XXX, OP_REP_S: begin
				case (op)
					OP_DO_EA, OP_DOR_EA, OP_REP_EA: begin
						u = dec_mmmrrr(u, ir[13:11], ir[10:8], ext); u.rdx = !ir[6]; u.rdy = ir[6]; u.v1 = ir[6] ? V_MY : V_MX; end
					OP_DO_AA, OP_DOR_AA, OP_REP_AA: begin
						u.abs = {18'd0, ir[13:8]}; u.rdx = !ir[6]; u.rdy = ir[6]; u.v1 = ir[6] ? V_MY : V_MX; end
					OP_DO_S, OP_DOR_S, OP_REP_S: begin u.v1 = V_RD; u.s1 = ir[13:8]; u.side = 1'b1; end
					default: begin u.v1 = V_IMM; u.abs = {12'd0, ir[3:0], ir[15:8]}; end
				endcase
				case (op)
					OP_DOFOREVER, OP_DORFOREVER: u.cls = C_DOF;
					OP_REP_EA, OP_REP_AA, OP_REP_XXX, OP_REP_S: u.cls = C_REP;
					default: u.cls = C_DO;
				endcase
				case (op)
					OP_DOR_EA, OP_DOR_AA, OP_DOR_XXX, OP_DOR_S, OP_DORFOREVER: u.psel = P_PCEXT;
					default: u.psel = P_EXT;
				endcase
			end
			OP_ENDDO: u.cls = C_ENDDO;
			OP_BRKCC: begin u.cls = C_BRK; u.cc = ir[3:0]; end
			OP_WAIT, OP_STOP: u.cls = C_WAIT;
			default: u.bad = 1'b1;
		endcase
	end

	u.len2 = len2;
	decode = u;
endfunction

// derived hazard information, evaluated in the A stage
function automatic uop_t derive(input uop_t i);
	uop_t u;
	u = i;
	if (u.w1) begin u.wm = u.wm | wmask6(u.w1i); if (ser6(u.w1i)) u.ser = 1'b1; if (stk6(u.w1i)) u.stk = 1'b1; end
	if (u.v1 == V_RD && u.side && u.s1 == 6'h3c) begin u.stk = 1'b1; u.ser = 1'b1; end
	if (u.v1 == V_RD && u.s1 == 6'h3d) u.stk = 1'b1;
	u.slowv = u.btc || (u.cls == C_BT) || ((u.v1 == V_RD) && u.side && ((u.s1[5:4] != 2'b00) || (u.cls != C_NONE) || (u.w1 && u.w1i[5:4] != 2'b00)));
	if (u.jsr || u.cls == C_RTS || u.cls == C_RTI || u.cls == C_DO || u.cls == C_DOF || u.cls == C_ENDDO || u.cls == C_BRK) u.stk = 1'b1;
	if (u.mul) begin u.xuse[u.m1] = 1'b1; if (!u.m2[2]) u.xuse[u.m2[1:0]] = 1'b1; end
	else case (u.bs)
		B_X: u.xuse = 4'b0011;
		B_Y: u.xuse = 4'b1100;
		B_R: u.xuse[u.br] = 1'b1;
		default: ;
	endcase
	derive = u;
endfunction

// conditional jump / call with an absolute target in the extension word (branch prediction)
function automatic logic is_cjabs(input logic [23:0] ir, input np_op_t op);
	case (op)
		OP_JCLR_EA, OP_JSET_EA, OP_JSCLR_EA, OP_JSSET_EA, OP_JCLR_AA, OP_JSET_AA, OP_JSCLR_AA, OP_JSSET_AA,
		OP_JCLR_PP, OP_JSET_PP, OP_JCLR_QQ, OP_JSET_QQ, OP_JCLR_S, OP_JSET_S, OP_JSCLR_S, OP_JSSET_S: is_cjabs = 1'b1;
		OP_JCC_EA, OP_JSCC_EA: is_cjabs = (ir[13:8] == 6'b110000);
		default: is_cjabs = 1'b0;
	endcase
endfunction
