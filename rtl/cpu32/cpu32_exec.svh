// cpu32: execution of one instruction, included in the ST_EXEC state of cpu32.sv. ph is the step, 63 = finish after a write.
// Each step either finishes (st <= ST_BOUND), goes on with the next step or calls the address engine (ea) / a bus access, which
// come back to ST_EXEC.
`define OPV opv_q
// operand: a register or immediate is taken now, memory when the bus delivers it (rd_mem)
`define RD(s, p) begin ph <= p; if (eak == 2'd2) begin rd_mem <= 1'b1; bus(1'b0, s, eaa, 32'd0, ST_EXEC); end else opv_q <= eaval(eak, ear, eaa, 32'd0); end
`define FIN st <= ST_BOUND
// the result goes into wres first and is written in step 62: one source for the register file and the bus instead of one per instruction
`define WEA(s, v) begin wres <= (v); wsz <= (s); ph <= 6'd62; end
`define PRIV if (!S) begin exception(8'd8, 2'd1); end else

if (ph == 6'd63) `FIN;
else if (ph == 6'd62) begin
	if (eak == 2'd0) begin rw({1'b0, 3'(ear)}, merge(wsz, D[ear], wres)); st <= ST_BOUND; end
	else if (eak == 2'd1) begin rw({1'b1, 3'(ear)}, wres); st <= ST_BOUND; end
	else begin ph <= 6'd63; bus(1'b1, wsz, eaa, wres & szmask(wsz), ST_EXEC); end
end
else case (op)
	//------------------------------------------------------------------------------------------------
	OP_BAD: begin dbg_bad <= 1'b1; exception(8'd4, 2'd1); end
	OP_ILLEGAL: exception(8'd4, 2'd1);
	OP_LINEA: exception(8'd10, 2'd1);
	OP_LINEF: exception(8'd11, 2'd1);
	OP_PRIV: exception(8'd8, 2'd1);
	OP_NOP: `FIN;
	OP_TRAP: exception(8'd32 + {4'd0, IR[3:0]}, 2'd0);
	OP_TRAPV: if (V) exception(8'd7, 2'd2); else `FIN;
	OP_RESET: `PRIV begin reset_out <= 1'b1; `FIN; end

	//------------------------------------------------------------------------------------------------
	OP_MOVE: case (ph)
		6'd0: begin
			logic [1:0] s;
			s = IR[13:12] == 2'd1 ? 2'd0 : IR[13:12] == 2'd3 ? 2'd1 : 2'd2;
			sz <= s; ea(IR[5:3], IR[2:0], s, 6'd1);
		end
		6'd1: `RD(sz, 6'd2)
		6'd2: begin sv <= `OPV; setnz(sz, `OPV); V <= 1'b0; C <= 1'b0; ea(IR[8:6], IR[11:9], sz, 6'd3); end
		// Musashi writes MOVE.L to -(An) as the low word first, then the high word
		6'd3: if (IR[8:6] == 3'd4 && sz == 2'd2) begin ph <= 6'd4; bus(1'b1, 2'd1, eaa + 32'd2, sv & 32'hffff, ST_EXEC); end else `WEA(sz, sv)
		default: begin ph <= 6'd63; bus(1'b1, 2'd1, eaa, sv >> 16, ST_EXEC); end
	endcase
	OP_MOVEA: case (ph)
		6'd0: begin sz <= IR[13:12] == 2'd3 ? 2'd1 : 2'd2; ea(IR[5:3], IR[2:0], IR[13:12] == 2'd3 ? 2'd1 : 2'd2, 6'd1); end
		6'd1: `RD(sz, 6'd2)
		default: begin rw({1'b1, 3'(IR[11:9])}, sz == 2'd1 ? sext(2'd1, `OPV) : `OPV); `FIN; end
	endcase
	OP_MOVEQ: begin rw({1'b0, 3'(IR[11:9])}, {{24{IR[7]}}, IR[7:0]}); N <= IR[7]; Z <= IR[7:0] == 8'd0; V <= 1'b0; C <= 1'b0; `FIN; end

	//------------------------------------------------------------------------------------------------
	// OR, SUB, CMP / EOR, AND, ADD with a data register
	OP_ALU: case (ph)
		6'd0: begin sz <= IR[7:6]; ea(IR[5:3], IR[2:0], IR[7:6], 6'd1); end
		6'd1: `RD(sz, 6'd2)
		default: begin
			logic [31:0] s_, d_, r;
			logic [36:0] as;
			logic lg, cmp;
			s_ = IR[8] ? D[IR[11:9]] : `OPV;
			d_ = IR[8] ? `OPV : D[IR[11:9]];
			lg = 1'b0; cmp = 1'b0; r = 32'd0; as = 37'd0;
			case (IR[15:12])
				4'h8: begin r = s_ | d_; lg = 1'b1; end
				4'hc: begin r = s_ & d_; lg = 1'b1; end
				4'hb: if (IR[8]) begin r = s_ ^ d_; lg = 1'b1; end else begin as = addsub(2'd1, sz, s_, d_, 1'b0, 1'b0); cmp = 1'b1; end
				4'h9: as = addsub(2'd1, sz, s_, d_, 1'b0, 1'b0);
				default: as = addsub(2'd0, sz, s_, d_, 1'b0, 1'b0);
			endcase
			if (lg) begin setnz(sz, r); V <= 1'b0; C <= 1'b0; end
			else begin r = as[36:5]; {N, Z, V, C} <= as[3:0]; if (!cmp) X <= as[4]; end
			if (cmp) `FIN;
			else if (IR[8]) `WEA(sz, r)
			else begin rw({1'b0, 3'(IR[11:9])}, merge(sz, D[IR[11:9]], r)); `FIN; end
		end
	endcase
	// ADDA, SUBA, CMPA
	OP_ALUA: case (ph)
		6'd0: begin sz <= IR[8] ? 2'd2 : 2'd1; ea(IR[5:3], IR[2:0], IR[8] ? 2'd2 : 2'd1, 6'd1); end
		6'd1: `RD(sz, 6'd2)
		default: begin
			logic [31:0] s_;
			logic [36:0] as;
			s_ = sext(sz, `OPV);
			as = addsub(2'd1, 2'd2, s_, A[IR[11:9]], 1'b0, 1'b0);
			case (IR[15:12])
				4'h9: rw({1'b1, 3'(IR[11:9])}, A[IR[11:9]] - s_);
				4'hd: rw({1'b1, 3'(IR[11:9])}, A[IR[11:9]] + s_);
				default: {N, Z, V, C} <= as[3:0];
			endcase
			`FIN;
		end
	endcase
	// ORI, ANDI, SUBI, ADDI, EORI, CMPI
	OP_IMM: case (ph)
		6'd0: begin sz <= IR[7:6]; ph <= 6'd1; fetch(IR[7:6] == 2'd2 ? 2'd2 : 2'd1, ST_EXEC); end
		6'd1: begin sv <= bdat & szmask(sz); ea(IR[5:3], IR[2:0], sz, 6'd2); end
		6'd2: `RD(sz, 6'd3)
		default: begin
			logic [31:0] r;
			logic [36:0] as;
			r = 32'd0; as = 37'd0;
			case (IR[11:9])
				3'd0: r = sv | `OPV;
				3'd1: r = sv & `OPV;
				3'd5: r = sv ^ `OPV;
				3'd2, 3'd6: as = addsub(2'd1, sz, sv, `OPV, 1'b0, 1'b0);
				default: as = addsub(2'd0, sz, sv, `OPV, 1'b0, 1'b0);
			endcase
			if (IR[11:9] == 3'd0 || IR[11:9] == 3'd1 || IR[11:9] == 3'd5) begin setnz(sz, r); V <= 1'b0; C <= 1'b0; `WEA(sz, r) end
			else if (IR[11:9] == 3'd6) begin {N, Z, V, C} <= as[3:0]; `FIN; end
			else begin {X, N, Z, V, C} <= as[4:0]; `WEA(sz, as[36:5]) end
		end
	endcase
	OP_IMMCCR: case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		default: begin
			case (IR[11:9])
				3'd0: {X, N, Z, V, C} <= {X, N, Z, V, C} | bdat[4:0];
				3'd1: {X, N, Z, V, C} <= {X, N, Z, V, C} & bdat[4:0];
				default: {X, N, Z, V, C} <= {X, N, Z, V, C} ^ bdat[4:0];
			endcase
			`FIN;
		end
	endcase
	OP_IMMSR: `PRIV case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		default: begin
			case (IR[11:9])
				3'd0: setsr((SR | bdat[15:0]) & 16'hf71f);
				3'd1: setsr((SR & bdat[15:0]) & 16'hf71f);
				default: setsr((SR ^ bdat[15:0]) & 16'hf71f);
			endcase
			`FIN;
		end
	endcase

	//------------------------------------------------------------------------------------------------
	OP_ADDQ: case (ph)
		6'd0: begin sz <= IR[7:6]; ea(IR[5:3], IR[2:0], IR[7:6], 6'd1); end
		6'd1: `RD(sz, 6'd2)
		default: begin
			logic [31:0] q;
			logic [36:0] as;
			q = {28'd0, IR[11:9] == 3'd0, IR[11:9]};
			if (eak == 2'd1) begin rw({1'b1, 3'(ear)}, IR[8] ? A[ear] - q : A[ear] + q); `FIN; end
			else begin as = addsub({1'b0, IR[8]}, sz, q, `OPV, 1'b0, 1'b0); {X, N, Z, V, C} <= as[4:0]; `WEA(sz, as[36:5]) end
		end
	endcase
	OP_SCC: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd0, 6'd1);
		default: `WEA(2'd0, ccok ? 32'hff : 32'h0)
	endcase
	OP_DBCC: case (ph)
		6'd0: begin
			if (ccok) begin PC <= PC + 32'd2; `FIN; end
			else begin
				logic [15:0] c;
				c = D[IR[2:0]][15:0] - 16'd1;
				rw({1'b0, 3'(IR[2:0])}, {D[IR[2:0]][31:16], c});
				if (c != 16'hffff) begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
				else begin PC <= PC + 32'd2; `FIN; end
			end
		end
		default: begin PC <= PPC + 32'd2 + {{16{bdat[15]}}, bdat[15:0]}; `FIN; end
	endcase
	OP_TRAPCC: begin
		logic [31:0] npc;
		npc = PC + (IR[2:0] == 3'd2 ? 32'd2 : IR[2:0] == 3'd3 ? 32'd4 : 32'd0);
		PC <= npc;
		if (ccok) begin exception(8'd7, 2'd2); end else `FIN;
	end
	OP_BCC: case (ph)
		6'd0: begin
			if (IR[7:0] == 8'h00) begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
			else if (IR[7:0] == 8'hff) begin ph <= 6'd1; fetch(2'd2, ST_EXEC); end
			else begin rv <= {{24{IR[7]}}, IR[7:0]}; ph <= 6'd2; end
		end
		6'd1: begin rv <= IR[7:0] == 8'h00 ? {{16{bdat[15]}}, bdat[15:0]} : bdat; ph <= 6'd2; end
		6'd2: begin
			if (IR[11:8] == 4'h1) begin rw({1'b1, 3'(7)}, A[7] - 32'd4); ph <= 6'd3; bus(1'b1, 2'd2, A[7] - 32'd4, PC, ST_EXEC); end
			else begin if (IR[11:8] == 4'h0 || ccok) PC <= PPC + 32'd2 + rv; `FIN; end
		end
		default: begin PC <= PPC + 32'd2 + rv; `FIN; end
	endcase
	OP_JMP: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd2, 6'd1);
		default: begin PC <= eaa; `FIN; end
	endcase
	OP_JSR: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd2, 6'd1);
		6'd1: begin rv <= eaa; rw({1'b1, 3'(7)}, A[7] - 32'd4); ph <= 6'd2; bus(1'b1, 2'd2, A[7] - 32'd4, PC, ST_EXEC); end
		default: begin PC <= rv; `FIN; end
	endcase
	OP_LEA: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd2, 6'd1);
		default: begin rw({1'b1, 3'(IR[11:9])}, eaa); `FIN; end
	endcase
	OP_PEA: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd2, 6'd1);
		default: begin rw({1'b1, 3'(7)}, A[7] - 32'd4); ph <= 6'd63; bus(1'b1, 2'd2, A[7] - 32'd4, eaa, ST_EXEC); end
	endcase
	OP_RTS: case (ph)
		6'd0: begin rw({1'b1, 3'(7)}, A[7] + 32'd4); ph <= 6'd1; bus(1'b0, 2'd2, A[7], 32'd0, ST_EXEC); end
		default: begin PC <= bdat; `FIN; end
	endcase
	OP_RTR: case (ph)
		6'd0: begin rw({1'b1, 3'(7)}, A[7] + 32'd2); ph <= 6'd1; bus(1'b0, 2'd1, A[7], 32'd0, ST_EXEC); end
		6'd1: begin {X, N, Z, V, C} <= bdat[4:0]; rw({1'b1, 3'(7)}, A[7] + 32'd4); ph <= 6'd2; bus(1'b0, 2'd2, A[7], 32'd0, ST_EXEC); end
		default: begin PC <= bdat; `FIN; end
	endcase
	OP_RTD: case (ph)
		6'd0: begin rw({1'b1, 3'(7)}, A[7] + 32'd4); ph <= 6'd1; bus(1'b0, 2'd2, A[7], 32'd0, ST_EXEC); end
		6'd1: begin rv <= bdat; ph <= 6'd2; fetch(2'd1, ST_EXEC); end
		default: begin rw({1'b1, 3'(7)}, A[7] + {{16{bdat[15]}}, bdat[15:0]}); PC <= rv; `FIN; end
	endcase
	OP_RTE: `PRIV case (ph)
		6'd0: begin ph <= 6'd1; bus(1'b0, 2'd1, A[7] + 32'd6, 32'd0, ST_EXEC); end
		6'd1: begin
			msk[3:0] <= bdat[15:12];
			if (bdat[15:12] > 4'd2) exception(8'd14, 2'd0);
			else begin rw({1'b1, 3'(7)}, A[7] + 32'd2); ph <= 6'd2; bus(1'b0, 2'd1, A[7], 32'd0, ST_EXEC); end
		end
		6'd2: begin
			if (msk[3:0] == 4'd1) begin
				// throwaway frame: SR without interrupt check, then the next frame
				rw({1'b1, 3'(7)}, A[7] + 32'd6); {T1, T0, S, M} <= bdat[15:12]; IM <= bdat[10:8]; {X, N, Z, V, C} <= bdat[4:0]; ph <= 6'd0;
			end else begin rv <= bdat; rw({1'b1, 3'(7)}, A[7] + 32'd4); ph <= 6'd3; bus(1'b0, 2'd2, A[7], 32'd0, ST_EXEC); end
		end
		default: begin
			logic [31:0] na;
			logic [15:0] ns;
			na = A[7] + (msk[3:0] == 4'd2 ? 32'd6 : 32'd2);
			ns = rv[15:0] & 16'hf71f;
			PC <= bdat;
			{T1, T0, S, M} <= ns[15:12]; IM <= ns[10:8]; {X, N, Z, V, C} <= ns[4:0];
			if (!ns[13]) begin rw({1'b1, 3'(7)}, osp); osp <= na; end else rw({1'b1, 3'(7)}, na);
			`FIN;
		end
	endcase
	OP_LINK: case (ph)
		6'd0: begin rw({1'b1, 3'(7)}, A[7] - 32'd4); ph <= 6'd1; bus(1'b1, 2'd2, A[7] - 32'd4, IR[2:0] == 3'd7 ? A[7] - 32'd4 : A[IR[2:0]], ST_EXEC); end
		6'd1: begin ph <= 6'd2; fetch(IR[11:8] == 4'h8 ? 2'd2 : 2'd1, ST_EXEC); end
		default: begin
			rw({1'b1, 3'(IR[2:0])}, A[7]);
			rw({1'b1, 3'(7)}, A[7] + (IR[11:8] == 4'h8 ? bdat : {{16{bdat[15]}}, bdat[15:0]}));
			`FIN;
		end
	endcase
	OP_UNLK: case (ph)
		6'd0: begin ph <= 6'd1; bus(1'b0, 2'd2, A[IR[2:0]], 32'd0, ST_EXEC); end
		default: begin
			if (IR[2:0] == 3'd7) rw({1'b1, 3'(7)}, bdat);
			else begin rw({1'b1, 3'(7)}, A[IR[2:0]] + 32'd4); rw({1'b1, 3'(IR[2:0])}, bdat); end
			`FIN;
		end
	endcase

	//------------------------------------------------------------------------------------------------
	OP_MOVEM: case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		6'd1: begin
			msk <= bdat[15:0]; sz <= IR[6] ? 2'd2 : 2'd1; mi <= 5'd0;
			if (IR[5:3] == 3'd3 || IR[5:3] == 3'd4) begin dea <= A[IR[2:0]]; ph <= 6'd3; end
			else ea(IR[5:3], IR[2:0], IR[6] ? 2'd2 : 2'd1, 6'd2);
		end
		6'd2: begin dea <= eaa; ph <= 6'd3; end
		6'd3: begin
			logic [31:0] b;
			b = IR[6] ? 32'd4 : 32'd2;
			if (mi == 5'd16) begin
				if (IR[5:3] == 3'd3 || IR[5:3] == 3'd4) rw({1'b1, 3'(IR[2:0])}, dea);
				`FIN;
			end else if (!msk[mi[3:0]]) mi <= mi + 5'd1;
			else begin
				mi <= mi + 5'd1;
				// Musashi writes a long to -(An) as the low word first, then the high word
				if (IR[5:3] == 3'd4 && IR[6]) begin
					rv <= rget(4'd15 - mi[3:0]); dea <= dea - b; ph <= 6'd5;
					bus(1'b1, 2'd1, dea - b + 32'd2, rget(4'd15 - mi[3:0]) & 32'hffff, ST_EXEC);
				end
				else if (IR[5:3] == 3'd4) begin dea <= dea - b; bus(1'b1, sz, dea - b, rget(4'd15 - mi[3:0]) & szmask(sz), ST_EXEC); end
				else if (!IR[10]) begin dea <= dea + b; bus(1'b1, sz, dea, rget(mi[3:0]) & szmask(sz), ST_EXEC); end
				else begin dea <= dea + b; ph <= 6'd4; bus(1'b0, sz, dea, 32'd0, ST_EXEC); end
			end
		end
		6'd5: begin ph <= 6'd3; bus(1'b1, 2'd1, dea, {16'd0, rv[31:16]}, ST_EXEC); end
		default: begin
			logic [3:0] r;
			r = mi[3:0] - 4'd1;
			if (r[3]) rw({1'b1, 3'(r[2:0])}, sext(sz, bdat)); else rw({1'b0, 3'(r[2:0])}, sext(sz, bdat));
			ph <= 6'd3;
		end
	endcase
	OP_MOVEP: case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		6'd1: begin dea <= A[IR[2:0]] + {{16{bdat[15]}}, bdat[15:0]}; mi <= 5'd0; rv <= 32'd0; ph <= 6'd2; end
		6'd2: begin
			logic [4:0] cnt;
			cnt = IR[6] ? 5'd4 : 5'd2;
			if (mi == cnt) begin
				if (!IR[7]) rw({1'b0, 3'(IR[11:9])}, IR[6] ? rv : {D[IR[11:9]][31:16], rv[15:0]});
				`FIN;
			end else if (IR[7]) begin
				mi <= mi + 5'd1;
				bus(1'b1, 2'd0, dea + {26'd0, mi, 1'b0}, (D[IR[11:9]] >> (5'd8 * (cnt - 5'd1 - mi))) & 32'hff, ST_EXEC);
			end else begin ph <= 6'd3; bus(1'b0, 2'd0, dea + {26'd0, mi, 1'b0}, 32'd0, ST_EXEC); end
		end
		default: begin rv <= {rv[23:0], bdat[7:0]}; mi <= mi + 5'd1; ph <= 6'd2; end
	endcase

	//------------------------------------------------------------------------------------------------
	// NEGX, CLR, NEG, NOT
	OP_UNARY: case (ph)
		6'd0: begin sz <= IR[7:6]; ea(IR[5:3], IR[2:0], IR[7:6], 6'd1); end
		6'd1: if (IR[11:8] == 4'h2) ph <= 6'd2; else `RD(sz, 6'd2)
		default: begin
			logic [36:0] as;
			case (IR[11:8])
				4'h0: begin as = addsub(2'd3, sz, `OPV, 32'd0, X, Z); {X, N, Z, V, C} <= as[4:0]; `WEA(sz, as[36:5]) end
				4'h2: begin N <= 1'b0; Z <= 1'b1; V <= 1'b0; C <= 1'b0; `WEA(sz, 32'd0) end
				4'h4: begin as = addsub(2'd1, sz, `OPV, 32'd0, 1'b0, 1'b0); {X, N, Z, V, C} <= as[4:0]; `WEA(sz, as[36:5]) end
				default: begin setnz(sz, ~`OPV); V <= 1'b0; C <= 1'b0; `WEA(sz, ~`OPV) end
			endcase
		end
	endcase
	OP_TST: case (ph)
		6'd0: begin sz <= IR[7:6]; ea(IR[5:3], IR[2:0], IR[7:6], 6'd1); end
		6'd1: `RD(sz, 6'd2)
		default: begin setnz(sz, `OPV); V <= 1'b0; C <= 1'b0; `FIN; end
	endcase
	OP_TAS: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd0, 6'd1);
		6'd1: `RD(2'd0, 6'd2)
		default: begin setnz(2'd0, `OPV); V <= 1'b0; C <= 1'b0; `WEA(2'd0, `OPV | 32'h80) end
	endcase
	OP_SWAP: begin
		logic [31:0] r;
		r = {D[IR[2:0]][15:0], D[IR[2:0]][31:16]};
		rw({1'b0, 3'(IR[2:0])}, r); setnz(2'd2, r); V <= 1'b0; C <= 1'b0; `FIN;
	end
	OP_EXT: begin
		logic [31:0] d;
		d = D[IR[2:0]];
		case (IR[8:6])
			3'd2: begin rw({1'b0, 3'(IR[2:0])}, {d[31:16], {8{d[7]}}, d[7:0]}); N <= d[7]; Z <= d[7:0] == 8'd0; end
			3'd3: begin rw({1'b0, 3'(IR[2:0])}, {{16{d[15]}}, d[15:0]}); N <= d[15]; Z <= d[15:0] == 16'd0; end
			default: begin rw({1'b0, 3'(IR[2:0])}, {{24{d[7]}}, d[7:0]}); N <= d[7]; Z <= d[7:0] == 8'd0; end
		endcase
		V <= 1'b0; C <= 1'b0; `FIN;
	end
	OP_EXG: begin
		case (IR[7:3])
			5'b01000: begin rw({1'b0, 3'(IR[11:9])}, D[IR[2:0]]); rw({1'b0, 3'(IR[2:0])}, D[IR[11:9]]); end
			5'b01001: begin rw({1'b1, 3'(IR[11:9])}, A[IR[2:0]]); rw({1'b1, 3'(IR[2:0])}, A[IR[11:9]]); end
			default:  begin rw({1'b0, 3'(IR[11:9])}, A[IR[2:0]]); rw({1'b1, 3'(IR[2:0])}, D[IR[11:9]]); end
		endcase
		`FIN;
	end

	//------------------------------------------------------------------------------------------------
	// BCD (Musashi: N and V of the undefined cases as it computes them, Z only cleared)
	OP_NBCD, OP_BCD: begin
		if (op == OP_BCD && !IR[3]) begin
			sv <= D[IR[2:0]]; dv <= D[IR[11:9]]; ph <= 6'd10;
		end
		if (op == OP_BCD && IR[3]) case (ph)
			6'd0: begin
				logic [31:0] a;
				a = A[IR[2:0]] - (IR[2:0] == 3'd7 ? 32'd2 : 32'd1);
				rw({1'b1, 3'(IR[2:0])}, a); ph <= 6'd1; bus(1'b0, 2'd0, a, 32'd0, ST_EXEC);
			end
			6'd1: begin
				logic [31:0] a;
				a = A[IR[11:9]] - (IR[11:9] == 3'd7 ? 32'd2 : 32'd1);
				sv <= bdat; rw({1'b1, 3'(IR[11:9])}, a); dea <= a; ph <= 6'd2; bus(1'b0, 2'd0, a, 32'd0, ST_EXEC);
			end
			6'd2: begin dv <= bdat; ph <= 6'd10; end
			default: ;
		endcase
		if (op == OP_NBCD) case (ph)
			6'd0: ea(IR[5:3], IR[2:0], 2'd0, 6'd1);
			6'd1: `RD(2'd0, 6'd2)
			6'd2: begin dv <= `OPV; ph <= 6'd10; end
			default: ;
		endcase
		if (ph == 6'd10) begin
			logic [31:0] res, vv;
			logic cc;
			if (op == OP_NBCD) begin
				res = (32'h9a - (dv & 32'hff) - {31'd0, X}) & 32'hff;
				if (res != 32'h9a) begin
					vv = ~res;
					if ((res & 32'h0f) == 32'h0a) res = (res & 32'hf0) + 32'h10;
					res = res & 32'hff;
					V <= vv[7] & res[7];
					if (res[7:0] != 8'd0) Z <= 1'b0;
					C <= 1'b1; X <= 1'b1;
				end else begin V <= 1'b0; C <= 1'b0; X <= 1'b0; end
				N <= res[7];
				`WEA(2'd0, res)
			end else begin
				if (IR[15:12] == 4'hc) begin
					res = {28'd0, sv[3:0]} + {28'd0, dv[3:0]} + {31'd0, X};
					vv = ~res;
					if (res > 32'd9) res = res + 32'd6;
					res = res + (sv & 32'hf0) + (dv & 32'hf0);
					cc = res > 32'h99;
					if (cc) res = res - 32'ha0;
				end else begin
					res = {28'd0, dv[3:0]} - {28'd0, sv[3:0]} - {31'd0, X};
					vv = ~res;
					if (res > 32'd9) res = res - 32'd6;
					res = res + (dv & 32'hf0) - (sv & 32'hf0);
					cc = res > 32'h99;
					if (cc) res = res + 32'ha0;
				end
				X <= cc; C <= cc;
				V <= vv[7] & res[7];
				N <= res[7];
				if (res[7:0] != 8'd0) Z <= 1'b0;
				if (!IR[3]) begin rw({1'b0, 3'(IR[11:9])}, {D[IR[11:9]][31:8], res[7:0]}); `FIN; end
				else begin ph <= 6'd63; bus(1'b1, 2'd0, dea, res & 32'hff, ST_EXEC); end
			end
		end
	end
	// ADDX / SUBX
	OP_ADDX: begin
		logic [31:0] b;
		b = IR[7:6] == 2'd2 ? 32'd4 : IR[7:6] == 2'd1 ? 32'd2 : 32'd1;
		sz <= IR[7:6];
		if (!IR[3]) begin sv <= D[IR[2:0]]; dv <= D[IR[11:9]]; ph <= 6'd10; end
		else case (ph)
			6'd0: begin
				logic [31:0] a;
				a = A[IR[2:0]] - ((IR[2:0] == 3'd7 && IR[7:6] == 2'd0) ? 32'd2 : b);
				rw({1'b1, 3'(IR[2:0])}, a); ph <= 6'd1; bus(1'b0, IR[7:6], a, 32'd0, ST_EXEC);
			end
			6'd1: begin
				logic [31:0] a;
				a = A[IR[11:9]] - ((IR[11:9] == 3'd7 && IR[7:6] == 2'd0) ? 32'd2 : b);
				sv <= bdat; rw({1'b1, 3'(IR[11:9])}, a); dea <= a; ph <= 6'd2; bus(1'b0, IR[7:6], a, 32'd0, ST_EXEC);
			end
			6'd2: begin dv <= bdat; ph <= 6'd10; end
			default: ;
		endcase
		if (ph == 6'd10) begin
			logic [36:0] as;
			as = addsub(IR[15:12] == 4'h9 ? 2'd3 : 2'd2, sz, sv, dv, X, Z);
			{X, N, Z, V, C} <= as[4:0];
			if (!IR[3]) begin rw({1'b0, 3'(IR[11:9])}, merge(sz, D[IR[11:9]], as[36:5])); `FIN; end
			else begin ph <= 6'd63; bus(1'b1, sz, dea, as[36:5], ST_EXEC); end
		end
	end
	OP_CMPM: case (ph)
		6'd0: begin
			logic [31:0] b;
			b = IR[7:6] == 2'd2 ? 32'd4 : IR[7:6] == 2'd1 ? 32'd2 : ((IR[2:0] == 3'd7) ? 32'd2 : 32'd1);
			sz <= IR[7:6]; rw({1'b1, 3'(IR[2:0])}, A[IR[2:0]] + b); ph <= 6'd1; bus(1'b0, IR[7:6], A[IR[2:0]], 32'd0, ST_EXEC);
		end
		6'd1: begin
			logic [31:0] b;
			b = sz == 2'd2 ? 32'd4 : sz == 2'd1 ? 32'd2 : ((IR[11:9] == 3'd7) ? 32'd2 : 32'd1);
			sv <= bdat; rw({1'b1, 3'(IR[11:9])}, A[IR[11:9]] + b); ph <= 6'd2; bus(1'b0, sz, A[IR[11:9]], 32'd0, ST_EXEC);
		end
		default: begin
			logic [36:0] as;
			as = addsub(2'd1, sz, sv, bdat, 1'b0, 1'b0); {N, Z, V, C} <= as[3:0]; `FIN;
		end
	endcase

	//------------------------------------------------------------------------------------------------
	OP_MULW: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd1, 6'd1);
		6'd1: `RD(2'd1, 6'd2)
		default: begin
			logic [31:0] r, v, d;
			v = `OPV; d = D[IR[11:9]];
			if (IR[8]) r = $signed({{16{v[15]}}, v[15:0]}) * $signed({{16{d[15]}}, d[15:0]});
			else r = {16'd0, v[15:0]} * {16'd0, d[15:0]};
			rw({1'b0, 3'(IR[11:9])}, r); setnz(2'd2, r); V <= 1'b0; C <= 1'b0; `FIN;
		end
	endcase
	OP_DIVW: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd1, 6'd1);
		6'd1: `RD(2'd1, 6'd2)
		6'd2: begin
			logic [15:0] s_;
			s_ = `OPV;
			if (s_ == 16'd0) exception(8'd5, 2'd2);
			else if (IR[8] && D[IR[11:9]] == 32'h80000000 && s_ == 16'hffff) begin
				Z <= 1'b1; N <= 1'b0; V <= 1'b0; C <= 1'b0; rw({1'b0, 3'(IR[11:9])}, 32'd0); `FIN;
			end else divgo(IR[8] ? {{32{D[IR[11:9]][31]}}, D[IR[11:9]]} : {32'd0, D[IR[11:9]]},
			               IR[8] ? {{16{s_[15]}}, s_} : {16'd0, s_}, IR[8], 6'd3);
		end
		default: begin
			logic [31:0] q;
			q = dq[31:0];
			if (IR[8] ? (q != {{16{q[15]}}, q[15:0]}) : (dq[63:16] != 48'd0)) V <= 1'b1;
			else begin rw({1'b0, 3'(IR[11:9])}, {dr[15:0], q[15:0]}); Z <= q == 32'd0; N <= q[15]; V <= 1'b0; C <= 1'b0; end
			`FIN;
		end
	endcase
	OP_MULL: case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		6'd1: begin EXT <= bdat[15:0]; ea(IR[5:3], IR[2:0], 2'd2, 6'd2); end
		6'd2: `RD(2'd2, 6'd3)
		6'd3: begin
			logic [31:0] v, d;
			v = `OPV; d = D[EXT[14:12]];
			if (EXT[11]) prod <= $signed({{32{v[31]}}, v}) * $signed({{32{d[31]}}, d});
			else prod <= {32'd0, v} * {32'd0, d};
			ph <= 6'd4;
		end
		default: begin
			C <= 1'b0;
			if (!EXT[10]) begin
				Z <= prod[31:0] == 32'd0; N <= prod[31];
				V <= EXT[11] ? (prod[63:32] != {32{prod[31]}}) : (prod[63:32] != 32'd0);
				rw({1'b0, 3'(EXT[14:12])}, prod[31:0]);
			end else begin
				Z <= (prod[31:0] | prod[63:32]) == 32'd0; N <= prod[63]; V <= 1'b0;
				rw({1'b0, 3'(EXT[2:0])}, prod[63:32]); rw({1'b0, 3'(EXT[14:12])}, prod[31:0]);
			end
			`FIN;
		end
	endcase
	OP_DIVL: case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		6'd1: begin EXT <= bdat[15:0]; ea(IR[5:3], IR[2:0], 2'd2, 6'd2); end
		6'd2: `RD(2'd2, 6'd3)
		6'd3: begin
			if (`OPV == 32'd0) exception(8'd5, 2'd2);
			else if (EXT[10]) divgo({D[EXT[2:0]], D[EXT[14:12]]}, `OPV, EXT[11], 6'd4);
			else divgo(EXT[11] ? {{32{D[EXT[14:12]][31]}}, D[EXT[14:12]]} : {32'd0, D[EXT[14:12]]}, `OPV, EXT[11], 6'd4);
		end
		default: begin
			if (EXT[10] && (EXT[11] ? (dq[63:32] != {32{dq[31]}}) : (dq[63:32] != 32'd0))) V <= 1'b1;
			else begin
				rw({1'b0, 3'(EXT[2:0])}, dr); rw({1'b0, 3'(EXT[14:12])}, dq[31:0]);
				N <= dq[31]; Z <= dq[31:0] == 32'd0; V <= 1'b0; C <= 1'b0;
			end
			`FIN;
		end
	endcase

	//------------------------------------------------------------------------------------------------
	OP_CHK: case (ph)
		6'd0: begin sz <= IR[7] ? 2'd1 : 2'd2; ea(IR[5:3], IR[2:0], IR[7] ? 2'd1 : 2'd2, 6'd1); end
		6'd1: `RD(sz, 6'd2)
		default: begin
			logic [31:0] s_, b_;
			s_ = sext(sz, D[IR[11:9]]); b_ = sext(sz, `OPV);
			Z <= iszero(sz, s_); V <= 1'b0; C <= 1'b0;
			if (!s_[31] && $signed(s_) <= $signed(b_)) `FIN;
			else begin N <= s_[31]; exception(8'd6, 2'd2); end
		end
	endcase
	OP_CHK2: case (ph)
		6'd0: begin sz <= IR[10:9]; ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		6'd1: begin EXT <= bdat[15:0]; ea(IR[5:3], IR[2:0], sz, 6'd2); end
		6'd2: begin ph <= 6'd3; bus(1'b0, sz, eaa, 32'd0, ST_EXEC); end
		6'd3: begin sv <= bdat; ph <= 6'd4; bus(1'b0, sz, eaa + (sz == 2'd2 ? 32'd4 : sz == 2'd1 ? 32'd2 : 32'd1), 32'd0, ST_EXEC); end
		6'd4: begin                                                    // register, comparison and exception in steps of their own (timing)
			logic [31:0] cp;
			cp = rget(EXT[15:12]) & szmask(sz);
			dv <= EXT[15] ? cp : sext(sz, cp);
			ph <= 6'd5;
		end
		6'd5: begin
			logic [31:0] lo, hi;
			lo = sext(sz, sv); hi = sext(sz, bdat);
			Z <= (hi == dv) || (lo == dv);
			C <= $signed(dv) < $signed(lo) || $signed(dv) > $signed(hi);
			ph <= 6'd6;
		end
		default: if (C && EXT[11]) exception(8'd6, 2'd2); else `FIN;
	endcase

	//------------------------------------------------------------------------------------------------
	OP_BIT: case (ph)
		6'd0: begin
			if (!IR[8]) begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
			else begin sv <= D[IR[11:9]]; ea(IR[5:3], IR[2:0], IR[5:3] == 3'd0 ? 2'd2 : 2'd0, 6'd2); end
		end
		6'd1: begin sv <= bdat; ea(IR[5:3], IR[2:0], IR[5:3] == 3'd0 ? 2'd2 : 2'd0, 6'd2); end
		6'd2: `RD(2'd0, 6'd3)
		default: begin
			logic [31:0] v, m;
			v = `OPV;
			m = (eak == 2'd0) ? (32'd1 << sv[4:0]) : (32'd1 << sv[2:0]);
			Z <= (v & m) == 32'd0;
			case (IR[7:6])
				2'd0: `FIN;
				2'd1: `WEA(eak == 2'd0 ? 2'd2 : 2'd0, v ^ m)
				2'd2: `WEA(eak == 2'd0 ? 2'd2 : 2'd0, v & ~m)
				default: `WEA(eak == 2'd0 ? 2'd2 : 2'd0, v | m)
			endcase
		end
	endcase

	//------------------------------------------------------------------------------------------------
	OP_SHR: case (ph)
		6'd0: shstart(IR[4:3], IR[8], IR[7:6], D[IR[2:0]], IR[5] ? D[IR[11:9]][5:0] : {2'd0, IR[11:9] == 3'd0, IR[11:9]}, 6'd1);
		default: begin
			logic nz;
			nz = IR[5] ? D[IR[11:9]][5:0] != 6'd0 : 1'b1;
			rw({1'b0, 3'(IR[2:0])}, merge(sz, D[IR[2:0]], shv));
			setnz(sz, shv);
			case (IR[4:3])
				2'd0, 2'd1: begin if (nz) X <= shx; C <= nz && shc; V <= IR[4:3] == 2'd0 && sho; end
				2'd2: begin X <= shx; C <= shc; V <= 1'b0; end
				default: begin C <= nz && shc; V <= 1'b0; end
			endcase
			`FIN;
		end
	endcase
	OP_SHM: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd1, 6'd1);
		6'd1: `RD(2'd1, 6'd2)
		6'd2: shstart(IR[10:9], IR[8], 2'd1, `OPV, 6'd1, 6'd3);
		default: begin
			setnz(2'd1, shv);
			case (IR[10:9])
				2'd0, 2'd1: begin X <= shx; C <= shc; V <= IR[10:9] == 2'd0 && sho; end
				2'd2: begin X <= shx; C <= shc; V <= 1'b0; end
				default: begin C <= shc; V <= 1'b0; end
			endcase
			`WEA(2'd1, shv)
		end
	endcase

	//------------------------------------------------------------------------------------------------
	OP_MOVEFSR: `PRIV case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd1, 6'd1);
		default: `WEA(2'd1, {16'd0, SR})
	endcase
	OP_MOVEFCCR: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd1, 6'd1);
		default: `WEA(2'd1, {27'd0, X, N, Z, V, C})
	endcase
	OP_MOVETCCR: case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd1, 6'd1);
		6'd1: `RD(2'd1, 6'd2)
		default: begin {X, N, Z, V, C} <= 5'(`OPV); `FIN; end
	endcase
	OP_MOVETSR: `PRIV case (ph)
		6'd0: ea(IR[5:3], IR[2:0], 2'd1, 6'd1);
		6'd1: `RD(2'd1, 6'd2)
		default: begin setsr(16'(`OPV) & 16'hf71f); `FIN; end
	endcase
	OP_MOVEUSP: `PRIV begin
		if (IR[3]) rw({1'b1, 3'(IR[2:0])}, osp); else osp <= A[IR[2:0]];
		`FIN;
	end
	OP_MOVEC: `PRIV case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		default: begin
			logic [31:0] v;
			logic ok;
			ok = 1'b1; v = 32'd0;
			case (bdat[11:0])
				12'h000: v = {29'd0, SFC};
				12'h001: v = {29'd0, DFC};
				12'h002: v = CACR;
				12'h800: v = osp;
				12'h801: v = VBR;
				default: ok = 1'b0;
			endcase
			if (!ok) exception(8'd4, 2'd1);
			else if (!IR[0]) begin
				if (bdat[15]) rw({1'b1, 3'(bdat[14:12])}, v); else rw({1'b0, 3'(bdat[14:12])}, v);
				`FIN;
			end else begin
				v = rget(bdat[15:12]);
				case (bdat[11:0])
					12'h000: SFC <= v[2:0];
					12'h001: DFC <= v[2:0];
					12'h002: CACR <= v & 32'h0f;
					12'h800: osp <= v;
					default: VBR <= v;
				endcase
				`FIN;
			end
		end
	endcase
	OP_MOVES: `PRIV case (ph)
		6'd0: begin sz <= IR[7:6]; ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		6'd1: begin EXT <= bdat[15:0]; ea(IR[5:3], IR[2:0], sz, 6'd2); end
		6'd2: begin
			if (EXT[11]) begin ph <= 6'd63; bus(1'b1, sz, eaa, rget(EXT[15:12]) & szmask(sz), ST_EXEC); end
			else begin ph <= 6'd3; bus(1'b0, sz, eaa, 32'd0, ST_EXEC); end
		end
		default: begin
			if (EXT[15]) rw({1'b1, 3'(EXT[14:12])}, sext(sz, bdat)); else rw({1'b0, 3'(EXT[14:12])}, merge(sz, D[EXT[14:12]], bdat));
			`FIN;
		end
	endcase
	OP_STOP: `PRIV case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		default: begin setsr(bdat[15:0] & 16'hf71f); stopped <= 1'b1; st <= ST_STOP; end
	endcase

	//------------------------------------------------------------------------------------------------
	// TBLU / TBLS as Musashi does them (its N only for bytes, Z only cleared, V unchanged); LPSTOP ends as illegal there too
	OP_TBL: case (ph)
		6'd0: begin ph <= 6'd1; fetch(2'd1, ST_EXEC); end
		6'd1: begin
			logic [15:0] w;
			logic bad;
			w = bdat[15:0];
			EXT <= w;
			bad = (w & 16'h0238) != 16'd0 || (!w[8] && IR[5:3] != 3'd0) || (w[8] && w[2:0] != 3'd0) || w[7:6] == 2'd3;
			if (w[8] && (IR[5:3] == 3'd0 || IR[5:3] == 3'd1 || IR[5:3] == 3'd3 || IR[5:3] == 3'd4 || (IR[5:3] == 3'd7 && IR[2:0] > 3'd3))) bad = 1'b1;
			if (bad) exception(8'd4, 2'd1);
			else if (w[8]) ea(IR[5:3], IR[2:0], 2'd2, 6'd2);
			else begin sv <= D[IR[2:0]]; dv <= D[w[2:0]]; ph <= 6'd5; end
		end
		6'd2: begin
			logic [31:0] a;
			a = eaa + ({24'd0, D[EXT[14:12]][15:8]} << EXT[7:6]);
			dea <= a; ph <= 6'd3; bus(1'b0, EXT[7:6], a, 32'd0, ST_EXEC);
		end
		6'd3: begin sv <= bdat; ph <= 6'd4; bus(1'b0, EXT[7:6], dea + (32'd1 << EXT[7:6]), 32'd0, ST_EXEC); end
		6'd4: begin dv <= bdat; ph <= 6'd5; end
		6'd5: begin
			logic [63:0] a, b, m;
			m = EXT[7:6] == 2'd0 ? 64'hff : EXT[7:6] == 2'd1 ? 64'hffff : 64'hffffffff;
			a = {32'd0, sv} & m; b = {32'd0, dv} & m;
			if (EXT[11]) begin
				a = EXT[7:6] == 2'd0 ? {{56{a[7]}}, a[7:0]} : EXT[7:6] == 2'd1 ? {{48{a[15]}}, a[15:0]} : {{32{a[31]}}, a[31:0]};
				b = EXT[7:6] == 2'd0 ? {{56{b[7]}}, b[7:0]} : EXT[7:6] == 2'd1 ? {{48{b[15]}}, b[15:0]} : {{32{b[31]}}, b[31:0]};
			end
			tbl_a <= a; tbl_d <= EXT[11] ? b - a : (b - a) & m; tbl_m <= m;
			ph <= 6'd6;
		end
		6'd6: begin tbl_p <= tbl_d * {56'd0, D[EXT[14:12]][7:0]}; ph <= 6'd7; end
		default: begin
			logic [63:0] res;
			logic [31:0] dx;
			logic sg, nr;
			sg = EXT[11]; nr = EXT[10];
			dx = D[EXT[14:12]];
			if (!nr) res = ((tbl_a + 64'($signed(tbl_p) >>> 8)) & tbl_m) | ({32'd0, dx} & ~tbl_m);
			else res = (tbl_a << 8) + tbl_p;
			if (!sg && nr && EXT[7:6] != 2'd2) res = res & tbl_m;
			if (sg && !nr) rw({1'b0, 3'(EXT[14:12])}, EXT[7:6] == 2'd0 ? {{24{res[7]}}, res[7:0]} : EXT[7:6] == 2'd1 ? {{16{res[15]}}, res[15:0]} : res[31:0]);
			else rw({1'b0, 3'(EXT[14:12])}, res[31:0]);
			N <= EXT[7:6] == 2'd0 && res[7];
			if (res == 64'd0) Z <= 1'b0;
			C <= 1'b0;
			`FIN;
		end
	endcase
	OP_LPSTOP: exception(8'd4, 2'd1);
	default: begin dbg_bad <= 1'b1; exception(8'd4, 2'd1); end
endcase
`undef OPV
`undef RD
`undef FIN
`undef WEA
`undef PRIV
