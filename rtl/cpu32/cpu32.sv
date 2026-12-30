// CPU32 (68331 core): 68000 instruction set plus the CPU32 additions (32 bit MUL/DIV, EXTB, LINK.L, RTD, MOVEC, MOVES, CHK2/CMP2,
// TRAPcc, TBLU/TBLS, LPSTOP, scaled index and the full extension word without memory indirection, 68010+ exception frames).
// Not cycle exact: a state machine that does one bus access or one step at a time.
// Behaviour follows Musashi as configured in gearmulator (68020 mode), it is compared with it instruction by instruction (sim/mw_cpu).
//
// Bus: bus_req stays set with stable address, size, direction and data until bus_ack. Read data is right aligned and valid with bus_ack.
// Sizes: 0 byte, 1 word, 2 long (any alignment, the system splits it). bus_prog marks instruction words.
// Interrupts: irq_level (0-7) and irq_vector (vector number, or 24 + level for an autovector) from the interrupt controller. The CPU takes
// a level above its mask between two instructions and acknowledges it with irq_ack for one cycle, irq_vector must be valid then.
module cpu32 (
	input  logic        clk,
	input  logic        rst,
	input  logic        ce,               // the CPU steps on clocks with ce (timing: every path inside is a multicycle path)
	input  logic [31:0] reset_pc,
	input  logic [31:0] reset_sp,

	output logic        bus_req,
	output logic        bus_we,
	output logic        bus_prog,
	output logic [1:0]  bus_sz,
	output logic [31:0] bus_addr,
	output logic [31:0] bus_wdata,
	input  logic [31:0] bus_rdata,
	input  logic        bus_ack,

	input  logic [2:0]  irq_level,
	input  logic [7:0]  irq_vector,
	output logic        irq_ack,
	output logic [2:0]  irq_ack_level,

	output logic        reset_out,       // RESET instruction
	output logic        stopped,         // STOP / LPSTOP

	input  logic        dbg_hold,        // test bench: do not start the next instruction
	output logic        dbg_insn,        // an instruction starts (pc = dbg_pc), registers hold the state before it
	output logic [31:0] dbg_pc,
	output logic        dbg_bad          // an instruction that is not implemented
);
	//==============================================================================================
	// registers
	//==============================================================================================
	logic [31:0] D [8];
	logic [31:0] A [8];                  // A[7] is the active stack pointer
	logic [31:0] osp;                    // the other stack pointer: USP while S = 1, SSP while S = 0
	logic [31:0] PC, PPC, VBR, CACR;
	logic [2:0]  SFC, DFC;
	logic        T1, T0, S, M;
	logic [2:0]  IM;
	logic        X, N, Z, V, C;
	wire  [15:0] SR = {T1, T0, S, M, 1'b0, IM, 3'b000, X, N, Z, V, C};

	logic [15:0] IR;
	logic [15:0] EXT;                    // second word (MOVEM mask, bit operation number, MUL/DIV/MOVEC/MOVES/CHK2/TBL word)

	//==============================================================================================
	// helpers
	//==============================================================================================
	function automatic logic [31:0] szmask(input logic [1:0] sz);
		szmask = sz == 2'd0 ? 32'h000000ff : sz == 2'd1 ? 32'h0000ffff : 32'hffffffff;
	endfunction
	function automatic logic msb(input logic [1:0] sz, input logic [31:0] v);
		msb = sz == 2'd0 ? v[7] : sz == 2'd1 ? v[15] : v[31];
	endfunction
	function automatic logic [31:0] sext(input logic [1:0] sz, input logic [31:0] v);
		sext = sz == 2'd0 ? {{24{v[7]}}, v[7:0]} : sz == 2'd1 ? {{16{v[15]}}, v[15:0]} : v;
	endfunction
	function automatic logic [31:0] merge(input logic [1:0] sz, input logic [31:0] old, input logic [31:0] v);
		merge = (old & ~szmask(sz)) | (v & szmask(sz));
	endfunction
	function automatic logic iszero(input logic [1:0] sz, input logic [31:0] v);
		iszero = (v & szmask(sz)) == 32'd0;
	endfunction
	// condition codes
	function automatic logic cond(input logic [3:0] cc, input logic n, input logic z, input logic v, input logic c);
		case (cc)
			4'h0: cond = 1'b1;           4'h1: cond = 1'b0;
			4'h2: cond = !c && !z;       4'h3: cond = c || z;
			4'h4: cond = !c;             4'h5: cond = c;
			4'h6: cond = !z;             4'h7: cond = z;
			4'h8: cond = !v;             4'h9: cond = v;
			4'ha: cond = !n;             4'hb: cond = n;
			4'hc: cond = n == v;         4'hd: cond = n != v;
			4'he: cond = !z && (n == v); default: cond = z || (n != v);
		endcase
	endfunction
	logic ccok;                           // condition of IR[11:8], registered (IR and the flags are stable when it is used)

	// add / subtract with flags {X N Z V C}; op 0 add, 1 sub, 2 addx, 3 subx (Z only cleared)
	function automatic logic [36:0] addsub(input logic [1:0] op, input logic [1:0] sz, input logic [31:0] s, input logic [31:0] d,
	                                       input logic xin, input logic zin);
		logic [32:0] r;
		logic [31:0] m, res;
		logic cx, vx, nx, zx, sm, dm, rm;
		m = szmask(sz);
		if (op[0]) r = {1'b0, d & m} - {1'b0, s & m} - {32'd0, op[1] & xin};
		else       r = {1'b0, d & m} + {1'b0, s & m} + {32'd0, op[1] & xin};
		res = r[31:0] & m;
		sm = msb(sz, s); dm = msb(sz, d); rm = msb(sz, res);
		cx = sz == 2'd0 ? r[8] : sz == 2'd1 ? r[16] : r[32];
		vx = op[0] ? ((sm ^ dm) & (rm ^ dm)) : ((sm ^ rm) & (dm ^ rm));
		nx = rm;
		zx = op[1] ? (zin && res == 32'd0) : (res == 32'd0);
		addsub = {res, cx, nx, zx, vx, cx};
	endfunction

	//==============================================================================================
	// state machine
	//==============================================================================================
	typedef enum logic [5:0] {
		ST_RESET, ST_BOUND, ST_FETCH, ST_DECODE, ST_EXEC,
		ST_EA, ST_EA_EXT, ST_EA_IX, ST_EA_BD, ST_EA_ABSL, ST_EA_IMM,
		ST_BUS, ST_EXC, ST_DIV, ST_STOP, ST_HALT, ST_DEC2, ST_SHIFT
	} st_t;
	st_t st, ret;
	logic [5:0] ph;                      // step within ST_EXEC
	logic [5:0] eph;                     // step within the exception sequence

	typedef enum logic [6:0] {
		OP_BAD, OP_ILLEGAL, OP_LINEA, OP_LINEF, OP_PRIV,
		OP_BIT, OP_MOVEP, OP_IMM, OP_IMMCCR, OP_IMMSR, OP_MOVES, OP_CHK2,
		OP_MOVE, OP_MOVEA,
		OP_UNARY, OP_MOVEFSR, OP_MOVEFCCR, OP_MOVETCCR, OP_MOVETSR, OP_CHK, OP_LEA, OP_NBCD, OP_SWAP, OP_PEA, OP_EXT, OP_MOVEM,
		OP_TST, OP_TAS, OP_MULL, OP_DIVL, OP_TRAP, OP_LINK, OP_UNLK, OP_MOVEUSP, OP_RESET, OP_NOP, OP_STOP, OP_RTE, OP_RTD,
		OP_RTS, OP_TRAPV, OP_RTR, OP_MOVEC, OP_JSR, OP_JMP,
		OP_ADDQ, OP_SCC, OP_DBCC, OP_TRAPCC,
		OP_BCC, OP_MOVEQ,
		OP_ALU, OP_ALUA, OP_ADDX, OP_BCD, OP_CMPM, OP_MULW, OP_DIVW, OP_EXG,
		OP_SHR, OP_SHM, OP_TBL, OP_LPSTOP
	} op_t;
	op_t op;

	// effective address engine
	logic [2:0]  eam, ear;               // mode, register
	logic [1:0]  eas;                    // size
	logic [1:0]  eak;                    // result: 0 data register, 1 address register, 2 memory, 3 immediate
	logic [31:0] eaa;                    // address or immediate value
	logic [31:0] eabase;                 // base for index / PC relative
	logic [15:0] eaext;
	logic [31:0] eabd;

	// bus
	logic [31:0] bdat;                   // data of the last read
	logic [1:0]  sz;                     // operation size
	logic [31:0] sv, dv, rv;             // source, destination, result
	logic [31:0] wres;                   // result to write to the effective address (step 62)
	logic [1:0]  wsz;
	logic [31:0] dea;                    // destination address (memory)
	logic [15:0] msk;                    // MOVEM mask
	logic [4:0]  mi;                     // MOVEM index
	logic [63:0] prod;

	// exceptions
	logic [7:0]  exv;                    // vector number
	logic        exint;                  // an interrupt
	logic [2:0]  exlvl;
	logic [1:0]  exfmt;                  // 0 format 0 with PC, 1 format 0 with PPC, 2 format 2
	logic [15:0] exsr;
	logic [31:0] expc;

	// divider
	logic [95:0] dvd;                    // {remainder, dividend -> quotient}
	logic [31:0] dvs;                    // divisor (magnitude)
	logic [6:0]  dvn;
	logic        dvneg_q, dvneg_r;

	logic        lvl7_q;                 // level 7 is edge triggered

	// 68000 style register select from a 4 bit number (D0-D7, A0-A7)
	function automatic logic [31:0] rget(input logic [3:0] r);
		rget = r[3] ? A[r[2:0]] : D[r[2:0]];
	endfunction

	// index register of an extension word
	function automatic logic [31:0] xidx(input logic [15:0] e);
		logic [31:0] x;
		x = e[15] ? A[e[14:12]] : D[e[14:12]];
		if (!e[11]) x = {{16{x[15]}}, x[15:0]};
		xidx = x << e[10:9];
	endfunction

	// operand value of the EA result (register or immediate), for memory the read data
	function automatic logic [31:0] eaval(input logic [1:0] k, input logic [2:0] r, input logic [31:0] a, input logic [31:0] b);
		case (k)
			2'd0: eaval = D[r];
			2'd1: eaval = A[r];
			2'd3: eaval = a;
			default: eaval = b;
		endcase
	endfunction

	// shifts and rotates, one bit per clock (ST_SHIFT): value, count, kind (0 AS, 1 LS, 2 ROX, 3 RO), left, X, C, V
	logic [31:0] shv; logic [5:0] shn; logic [1:0] shk; logic shl, shx, shc, sho;
	task automatic shstart(input logic [1:0] k, input logic l, input logic [1:0] s_, input logic [31:0] v, input logic [5:0] n, input logic [5:0] p);
		shv <= v & szmask(s_); shn <= n; shk <= k; shl <= l; shx <= X; shc <= 1'b0; sho <= 1'b0; sz <= s_;
		ph <= p; st <= ST_SHIFT;
	endtask

	// the operand of the effective address (register, immediate or memory)
	logic [31:0] opv_q;                  // operand of RD, used by the instruction steps
	logic        rd_mem;                 // the running bus access reads the operand of RD
	logic [63:0] tbl_a, tbl_d, tbl_m, tbl_p;

	//==============================================================================================
	// decode
	//==============================================================================================
	op_t dop;
	always_comb begin
		logic [15:0] i;
		i = IR;
		dop = OP_BAD;
		case (i[15:12])
			4'h0: begin
				if (i[8] && i[5:3] == 3'b001) dop = OP_MOVEP;
				else if (i[8]) dop = OP_BIT;                                  // dynamic bit
				else if (i[11:8] == 4'h8) dop = OP_BIT;                       // static bit
				else if (i[11:8] == 4'he) dop = OP_MOVES;
				else if (i[7:6] == 2'b11 && !i[11]) dop = OP_CHK2;
				else if (i[7:6] == 2'b11) dop = OP_ILLEGAL;                   // CAS
				else if ((i[11:9] == 3'd0 || i[11:9] == 3'd1 || i[11:9] == 3'd5) && i[5:0] == 6'h3c) dop = i[7:6] == 2'd0 ? OP_IMMCCR : i[7:6] == 2'd1 ? OP_IMMSR : OP_ILLEGAL;
				else if (i[11:9] != 3'd7 && i[11:9] != 3'd4) dop = OP_IMM;
				else dop = OP_ILLEGAL;
			end
			4'h1, 4'h2, 4'h3: dop = (i[8:6] == 3'b001) ? OP_MOVEA : OP_MOVE;
			4'h4: begin
				if (i[8:6] == 3'b111) dop = (i[5:3] == 3'b000) ? (i[11:9] == 3'd4 ? OP_EXT : OP_ILLEGAL) : OP_LEA;   // EXTB.L is $49C0
				else if (i[8:6] == 3'b110 || i[8:6] == 3'b100) dop = OP_CHK;
				else case (i[11:8])
					4'h0: dop = i[7:6] == 2'b11 ? OP_MOVEFSR : OP_UNARY;      // NEGX
					4'h2: dop = i[7:6] == 2'b11 ? OP_MOVEFCCR : OP_UNARY;     // CLR
					4'h4: dop = i[7:6] == 2'b11 ? OP_MOVETCCR : OP_UNARY;     // NEG
					4'h6: dop = i[7:6] == 2'b11 ? OP_MOVETSR : OP_UNARY;      // NOT
					4'h8: begin
						if (i[7:3] == 5'b00001) dop = OP_LINK;                    // LINK.L
						else if (i[7:6] == 2'b00) dop = OP_NBCD;
						else if (i[7:3] == 5'b01000) dop = OP_SWAP;
						else if (i[7:3] == 5'b01001) dop = OP_ILLEGAL;           // BKPT
						else if (i[7:6] == 2'b01) dop = OP_PEA;
						else if (i[5:3] == 3'b000) dop = OP_EXT;
						else dop = OP_MOVEM;
					end
					4'h9: dop = (i[7:3] == 5'b11000) ? OP_EXT : OP_BAD;        // EXTB.L
					4'ha: begin
						if (i == 16'h4afc || i == 16'h4afa || i == 16'h4afb) dop = OP_ILLEGAL;
						else if (i[7:6] == 2'b11) dop = OP_TAS;
						else dop = OP_TST;
					end
					4'hc: dop = i[7] ? OP_MOVEM : i[6] ? OP_DIVL : OP_MULL;
					4'he: begin
						if (i[7:6] == 2'b10) dop = OP_JSR;
						else if (i[7:6] == 2'b11) dop = OP_JMP;
						else if (i[7:4] == 4'h4) dop = OP_TRAP;
						else if (i[7:3] == 5'b01010) dop = OP_LINK;
						else if (i[7:3] == 5'b01011) dop = OP_UNLK;
						else if (i[7:4] == 4'h6) dop = OP_MOVEUSP;
						else case (i[7:0])
							8'h70: dop = OP_RESET; 8'h71: dop = OP_NOP; 8'h72: dop = OP_STOP; 8'h73: dop = OP_RTE;
							8'h74: dop = OP_RTD; 8'h75: dop = OP_RTS; 8'h76: dop = OP_TRAPV; 8'h77: dop = OP_RTR;
							8'h7a, 8'h7b: dop = OP_MOVEC;
							default: dop = OP_ILLEGAL;
						endcase
					end
					default: dop = OP_ILLEGAL;
				endcase
			end
			4'h5: begin
				if (i[7:6] != 2'b11) dop = OP_ADDQ;
				else if (i[5:3] == 3'b001) dop = OP_DBCC;
				else if (i[5:3] == 3'b111 && i[2:0] >= 3'd2) dop = i[2:0] <= 3'd4 ? OP_TRAPCC : OP_ILLEGAL;
				else dop = OP_SCC;
			end
			4'h6: dop = OP_BCC;
			4'h7: dop = i[8] ? OP_ILLEGAL : OP_MOVEQ;
			4'h8: begin
				if (i[8:6] == 3'b011 || i[8:6] == 3'b111) dop = OP_DIVW;
				else if (i[8:4] == 5'b10000) dop = OP_BCD;                   // SBCD
				else if (i[8:4] == 5'b10100 || i[8:4] == 5'b11000) dop = OP_ILLEGAL;   // PACK / UNPK
				else dop = OP_ALU;
			end
			4'h9, 4'hd: begin
				if (i[7:6] == 2'b11) dop = OP_ALUA;
				else if (i[8] && i[5:4] == 2'b00) dop = OP_ADDX;
				else dop = OP_ALU;
			end
			4'ha: dop = OP_LINEA;
			4'hb: begin
				if (i[7:6] == 2'b11) dop = OP_ALUA;                           // CMPA
				else if (i[8] && i[5:3] == 3'b001) dop = OP_CMPM;
				else dop = OP_ALU;                                            // CMP / EOR
			end
			4'hc: begin
				if (i[8:6] == 3'b011 || i[8:6] == 3'b111) dop = OP_MULW;
				else if (i[8:4] == 5'b10000) dop = OP_BCD;                   // ABCD
				else if (i[8:3] == 6'b101000 || i[8:3] == 6'b101001 || i[8:3] == 6'b110001) dop = OP_EXG;
				else dop = OP_ALU;
			end
			4'he: begin
				if (i[7:6] == 2'b11) dop = i[11] ? OP_ILLEGAL : OP_SHM;      // bit fields are not CPU32
				else dop = OP_SHR;
			end
			default: begin
				if (i[15:6] == 10'b1111100000) dop = OP_TBL;                  // TBL or LPSTOP ($F800 01C0)
				else dop = OP_LINEF;
			end
		endcase
	end

	//==============================================================================================
	// sequential part
	//==============================================================================================
	wire take_irq = (irq_level > IM) || (irq_level == 3'd7 && !lvl7_q);

	// start a bus access and return to state r afterwards
	task automatic bus(input logic we, input logic [1:0] s, input logic [31:0] a, input logic [31:0] d, input st_t r);
		bus_req <= 1'b1; bus_we <= we; bus_sz <= s; bus_addr <= a; bus_wdata <= d; bus_prog <= 1'b0;
		ret <= r; st <= ST_BUS;
	endtask
	task automatic fetch(input logic [1:0] s, input st_t r);
		bus_req <= 1'b1; bus_we <= 1'b0; bus_sz <= s; bus_addr <= PC; bus_wdata <= 32'd0; bus_prog <= 1'b1;
		PC <= PC + (s == 2'd2 ? 32'd4 : 32'd2);
		ret <= r; st <= ST_BUS;
	endtask
	// effective address of mode m, register r, size s, return to ST_EXEC step p
	task automatic ea(input logic [2:0] m, input logic [2:0] r, input logic [1:0] s, input logic [5:0] p);
		eam <= m; ear <= r; eas <= s; ph <= p;
		// register direct needs no address step
		if (m == 3'd0) eak <= 2'd0; else if (m == 3'd1) eak <= 2'd1; else st <= ST_EA;
	endtask
	task automatic exception(input logic [7:0] v, input logic [1:0] fmt);
		exv <= v; exint <= 1'b0; exfmt <= fmt; eph <= 6'd0; st <= ST_EXC;
	endtask
	// set the whole SR, switching stacks
	task automatic setsr(input logic [15:0] v);
		{T1, T0, S, M} <= {v[15], v[14], v[13], v[12]};
		IM <= v[10:8]; {X, N, Z, V, C} <= v[4:0];
		if (v[13] != S) begin rw({1'b1, 3'(7)}, osp); osp <= A[7]; end
	endtask
	// division of a signed or unsigned 64 bit dividend by a 32 bit divisor (not 0), continue at step p
	task automatic divgo(input logic [63:0] n, input logic [31:0] d, input logic sgn, input logic [5:0] p);
		dvneg_q <= sgn && (n[63] ^ d[31]);
		dvneg_r <= sgn && n[63];
		dvd <= {32'd0, (sgn && n[63]) ? 64'd0 - n : n};
		dvs <= (sgn && d[31]) ? 32'd0 - d : d;
		dvn <= 7'd64; ph <= p; st <= ST_DIV;
	endtask
	wire [63:0] dq = dvneg_q ? 64'd0 - dvd[63:0] : dvd[63:0];     // quotient
	wire [31:0] dr = dvneg_r ? 32'd0 - dvd[95:64] : dvd[95:64];   // remainder
	// register file writes go through two ports (applied at the end of the clock): fewer multiplexers in front of the registers.
	// The second write of a clock wins if both write the same register.
	logic        w1_en, w2_en;
	logic [3:0]  w1_i, w2_i;
	logic [31:0] w1_v, w2_v;
	logic        w1q_en, w2q_en;
	logic [3:0]  w1q_i, w2q_i;
	logic [31:0] w1q_v, w2q_v;
	task automatic rw(input logic [3:0] i, input logic [31:0] v);
		if (!w1_en) begin w1_en = 1'b1; w1_i = i; w1_v = v; end
		else begin w2_en = 1'b1; w2_i = i; w2_v = v; end
	endtask
	task automatic setnz(input logic [1:0] s, input logic [31:0] v);
		N <= msb(s, v); Z <= iszero(s, v);
	endtask
	assign dbg_pc = PPC;

	always_ff @(posedge clk) begin
		irq_ack <= 1'b0; dbg_insn <= 1'b0; reset_out <= 1'b0;
		if (rst) begin
			st <= ST_RESET; bus_req <= 1'b0; bus_we <= 1'b0; bus_prog <= 1'b0; bus_sz <= 2'd1; bus_addr <= 32'd0; bus_wdata <= 32'd0;
			for (int i = 0; i < 8; i++) begin D[i] <= 32'd0; A[i] <= 32'd0; end
			osp <= 32'd0; VBR <= 32'd0; CACR <= 32'd0; SFC <= 3'd0; DFC <= 3'd0;
			{T1, T0, M} <= 3'd0; S <= 1'b1; IM <= 3'd7; {X, N, Z, V, C} <= 5'b00100;	// Z as Musashi after reset
			PC <= reset_pc; A[7] <= reset_sp; rd_mem <= 1'b0; w1q_en <= 1'b0; w2q_en <= 1'b0; lvl7_q <= 1'b0; stopped <= 1'b0; dbg_bad <= 1'b0; ph <= 6'd0; IR <= 16'd0;
		end else if (ce) begin
			w1_en = 1'b0; w2_en = 1'b0; w1_i = 4'd0; w2_i = 4'd0; w1_v = 32'd0; w2_v = 32'd0;
			case (st)
			ST_RESET: st <= ST_BOUND;

			// ------------------------------------------------------------------------------------
			ST_BOUND: if (!dbg_hold) begin
				lvl7_q <= irq_level == 3'd7;
				if (take_irq) begin
					exint <= 1'b1; exlvl <= irq_level; exfmt <= 2'd0; eph <= 6'd0; st <= ST_EXC;
					irq_ack <= 1'b1; irq_ack_level <= irq_level; exv <= irq_vector;
				end else begin
					dbg_insn <= 1'b1;
					PPC <= PC;
					fetch(2'd1, ST_DECODE);
				end
			end
			ST_STOP: begin
				lvl7_q <= irq_level == 3'd7;
				if (take_irq) begin stopped <= 1'b0; st <= ST_BOUND; end
			end
			ST_HALT: ;

			// ------------------------------------------------------------------------------------
			ST_BUS: if (bus_ack) begin
				bus_req <= 1'b0; bdat <= bus_rdata; st <= ret;
				if (rd_mem) begin opv_q <= bus_rdata; rd_mem <= 1'b0; end
				if (ret == ST_DECODE) begin IR <= bus_rdata[15:0]; st <= ST_DEC2; end   // the opcode goes to IR directly
			end

			// ------------------------------------------------------------------------------------
			// effective address: result in eak / eaa, memory modes do not read the operand
			ST_EA: begin
				logic [31:0] inc;
				inc = eas == 2'd2 ? 32'd4 : eas == 2'd1 ? 32'd2 : (ear == 3'd7 ? 32'd2 : 32'd1);
				eak <= 2'd2;
				case (eam)
					3'd0: begin eak <= 2'd0; st <= ST_EXEC; end
					3'd1: begin eak <= 2'd1; st <= ST_EXEC; end
					3'd2: begin eaa <= A[ear]; st <= ST_EXEC; end
					3'd3: begin eaa <= A[ear]; rw({1'b1, 3'(ear)}, A[ear] + inc); st <= ST_EXEC; end
					3'd4: begin eaa <= A[ear] - inc; rw({1'b1, 3'(ear)}, A[ear] - inc); st <= ST_EXEC; end
					3'd5: begin eabase <= A[ear]; fetch(2'd1, ST_EA_EXT); end
					3'd6: begin eabase <= A[ear]; fetch(2'd1, ST_EA_IX); end
					default: case (ear)
						3'd0: fetch(2'd1, ST_EA_EXT);
						3'd1: fetch(2'd2, ST_EA_ABSL);
						3'd2: begin eabase <= PC; fetch(2'd1, ST_EA_EXT); end
						3'd3: begin eabase <= PC; fetch(2'd1, ST_EA_IX); end
						3'd4: begin eak <= 2'd3; fetch(eas == 2'd2 ? 2'd2 : 2'd1, ST_EA_IMM); end
						default: begin dbg_bad <= 1'b1; st <= ST_HALT; end
					endcase
				endcase
			end
			ST_EA_EXT: begin
				eaa <= (eam == 3'd7 && ear == 3'd0) ? {{16{bdat[15]}}, bdat[15:0]} : eabase + {{16{bdat[15]}}, bdat[15:0]};
				st <= ST_EXEC;
			end
			ST_EA_ABSL: begin eaa <= bdat; st <= ST_EXEC; end
			ST_EA_IMM: begin eaa <= eas == 2'd0 ? {24'd0, bdat[7:0]} : eas == 2'd1 ? {16'd0, bdat[15:0]} : bdat; st <= ST_EXEC; end
			ST_EA_IX: begin
				eaext <= bdat[15:0];
				if (!bdat[8]) begin
					eaa <= eabase + {{24{bdat[7]}}, bdat[7:0]} + xidx(bdat[15:0]);
					st <= ST_EXEC;
				end else begin
					// full format: base displacement, no memory indirection (CPU32)
					if (bdat[2:0] != 3'd0) dbg_bad <= 1'b1;
					if (bdat[5:4] == 2'd2) fetch(2'd1, ST_EA_BD);
					else if (bdat[5:4] == 2'd3) fetch(2'd2, ST_EA_BD);
					else begin
						eaa <= (bdat[7] ? 32'd0 : eabase) + (bdat[6] ? 32'd0 : xidx(bdat[15:0]));
						st <= ST_EXEC;
					end
				end
			end
			ST_EA_BD: begin
				eaa <= (eaext[7] ? 32'd0 : eabase) + (eaext[5:4] == 2'd2 ? {{16{bdat[15]}}, bdat[15:0]} : bdat) + (eaext[6] ? 32'd0 : xidx(eaext));
				st <= ST_EXEC;
			end

			// ------------------------------------------------------------------------------------
			ST_DECODE: begin IR <= bdat[15:0]; st <= ST_DEC2; end
			ST_DEC2: begin op <= dop; ph <= 6'd0; st <= ST_EXEC; end

			// ------------------------------------------------------------------------------------
			// exception: init (S, T), interrupts read the vector first, then the frame, traps the frame first
			ST_EXC: begin
				case (eph)
					6'd0: begin
						exsr <= SR;
						T1 <= 1'b0; T0 <= 1'b0;
						if (!S) begin rw({1'b1, 3'(7)}, osp); osp <= A[7]; end
						S <= 1'b1;
						if (exint) IM <= exlvl;
						expc <= exfmt == 2'd1 ? PPC : PC;
						eph <= exint ? 6'd1 : 6'd4;
					end
					// interrupt: vector, then the uninitialised interrupt vector if 0
					6'd1: begin eph <= 6'd2; bus(1'b0, 2'd2, VBR + {22'd0, exv, 2'b00}, 32'd0, ST_EXC); end
					6'd2: begin
						if (bdat == 32'd0) begin eph <= 6'd3; bus(1'b0, 2'd2, VBR + 32'd60, 32'd0, ST_EXC); end
						else begin rv <= bdat; eph <= 6'd4; end
					end
					6'd3: begin rv <= bdat; eph <= 6'd4; end
					// frame
					6'd4: begin
						if (exfmt == 2'd2) begin rw({1'b1, 3'(7)}, A[7] - 32'd4); eph <= 6'd5; bus(1'b1, 2'd2, A[7] - 32'd4, PPC, ST_EXC); end
						else begin rw({1'b1, 3'(7)}, A[7] - 32'd2); eph <= 6'd6; bus(1'b1, 2'd1, A[7] - 32'd2, {16'd0, 4'h0, 2'b00, exv, 2'b00}, ST_EXC); end
					end
					6'd5: begin rw({1'b1, 3'(7)}, A[7] - 32'd2); eph <= 6'd6; bus(1'b1, 2'd1, A[7] - 32'd2, {16'd0, 4'h2, 2'b00, exv, 2'b00}, ST_EXC); end
					6'd6: begin rw({1'b1, 3'(7)}, A[7] - 32'd4); eph <= 6'd7; bus(1'b1, 2'd2, A[7] - 32'd4, expc, ST_EXC); end
					6'd7: begin rw({1'b1, 3'(7)}, A[7] - 32'd2); eph <= exint ? 6'd9 : 6'd8; bus(1'b1, 2'd1, A[7] - 32'd2, {16'd0, exsr}, ST_EXC); end
					6'd8: begin eph <= 6'd10; bus(1'b0, 2'd2, VBR + {22'd0, exv, 2'b00}, 32'd0, ST_EXC); end
					6'd9: begin PC <= rv; st <= ST_BOUND; end
					default: begin PC <= bdat; st <= ST_BOUND; end
				endcase
			end

			// ------------------------------------------------------------------------------------
			// divider: unsigned 64/32, one bit per cycle
			ST_DIV: begin
				if (dvn != 7'd0) begin
					logic [32:0] t;
					t = dvd[95:63] - {1'b0, dvs};
					if (!t[32]) dvd <= {t[31:0], dvd[62:0], 1'b1};
					else dvd <= {dvd[94:0], 1'b0};
					dvn <= dvn - 7'd1;
				end else st <= ST_EXEC;
			end


			// ------------------------------------------------------------------------------------
			ST_SHIFT: begin
				if (shn == 6'd0) begin
					if (shk == 2'd2) shc <= shx;
					st <= ST_EXEC;
				end else begin
					logic m, o;
					logic [31:0] hb, nv;
					m = msb(sz, shv);
					hb = szmask(sz) ^ (szmask(sz) >> 1);
					nv = shv; o = 1'b0;
					case ({shk, shl})
						3'b001: begin o = m; nv = (shv << 1) & szmask(sz); if (msb(sz, nv) != m) sho <= 1'b1; shx <= o; end   // ASL
						3'b011: begin o = m; nv = (shv << 1) & szmask(sz); shx <= o; end                                      // LSL
						3'b000: begin o = shv[0]; nv = (shv >> 1) | (m ? hb : 32'd0); shx <= o; end                         // ASR
						3'b010: begin o = shv[0]; nv = shv >> 1; shx <= o; end                                               // LSR
						3'b101: begin o = m; nv = ((shv << 1) | {31'd0, shx}) & szmask(sz); shx <= o; end                    // ROXL
						3'b100: begin o = shv[0]; nv = (shv >> 1) | (shx ? hb : 32'd0); shx <= o; end                       // ROXR
						3'b111: begin nv = ((shv << 1) | {31'd0, m}) & szmask(sz); o = m; end                               // ROL
						default: begin nv = (shv >> 1) | (shv[0] ? hb : 32'd0); o = shv[0]; end                              // ROR
					endcase
					shv <= nv; shc <= o; shn <= shn - 6'd1;
				end
			end

			// ------------------------------------------------------------------------------------
			ST_EXEC: begin
				`include "cpu32_exec.svh"
			end
			default: st <= ST_HALT;
			endcase
			// the writes reach the register file one clock later (timing); no step reads a register in the clock after writing it
			w1q_en <= w1_en; w1q_i <= w1_i; w1q_v <= w1_v; w2q_en <= w2_en; w2q_i <= w2_i; w2q_v <= w2_v;
			if (w1q_en) begin if (w1q_i[3]) A[w1q_i[2:0]] <= w1q_v; else D[w1q_i[2:0]] <= w1q_v; end
			if (w2q_en) begin if (w2q_i[3]) A[w2q_i[2:0]] <= w2q_v; else D[w2q_i[2:0]] <= w2q_v; end
			ccok <= cond(IR[11:8], N, Z, V, C);
		end
	end
endmodule
