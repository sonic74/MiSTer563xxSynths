// Program selection by gamepad and keyboard. A key can arrive both as PS/2 key and as mapped joystick button: both are
// combined into one "held" state per action, only its start counts. Held steps repeat after half a second.
module prog_buttons #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk, rst,
	input  logic [31:0] joy,               // 0 right, 1 left, 2 down, 3 up, 4.. buttons: next, previous, +10, -10, bank
	input  logic [10:0] ps2_key,           // [10] toggles with every event, [9] pressed, [8] extended, [7:0] code
	input  logic        osd_next, osd_prev, // one clock pulses
	output logic        step_valid,
	output logic [7:0]  step,              // signed, added to the program number
	output logic        bank_next,
	input  logic        osd_save,
	output logic        save_req            // button 9, key S
);
	logic       tg, ks, sv_q;
	logic [4:0] key, held, held_q;         // next, previous, +10, -10, bank
	logic [2:0] kpg;                       // page up, page down (separate from the arrows)
	assign held = {joy[8] | key[4], joy[2] | joy[7] | key[3] | kpg[1], joy[3] | joy[6] | key[2] | kpg[0], joy[1] | joy[5] | key[1], joy[0] | joy[4] | key[0]};
	logic [25:0] tmr; logic [6:0] reps;
	wire [4:0]  start_ = held & ~held_q;
	wire        again = (tmr == 26'd0) && (|held[3:0]) && (reps != 7'd0) && (held == held_q);
	wire [4:0]  act = start_ | (again ? {1'b0, held[3:0]} : 5'd0);
	always_ff @(posedge clk) begin
		tg <= ps2_key[10];
		if (tg != ps2_key[10]) case (ps2_key[7:0])
			8'h74: key[0] <= ps2_key[9];
			8'h6b: key[1] <= ps2_key[9];
			8'h75: key[2] <= ps2_key[9];
			8'h72: key[3] <= ps2_key[9];
			8'h32: key[4] <= ps2_key[9];
			8'h1b: ks <= ps2_key[9];
			8'h7d: kpg[0] <= ps2_key[9];
			8'h7a: kpg[1] <= ps2_key[9];
			default: ;
		endcase
		held_q <= held; sv_q <= joy[9] | ks; save_req <= ((joy[9] | ks) && !sv_q) || osd_save;
		if (|start_) begin tmr <= 26'(CLK_HZ / 2); reps <= 7'd127; end      // limited, in case a release gets lost
		else if (again) begin tmr <= 26'(CLK_HZ / 8); reps <= reps - 7'd1; end
		else if (tmr != 26'd0) tmr <= tmr - 26'd1;
		step_valid <= (|act[3:0]) || osd_next || osd_prev; bank_next <= act[4];
		step <= (act[0] || osd_next) ? 8'd1 : (act[1] || osd_prev) ? 8'hff : act[2] ? 8'd10 : 8'hf6;
		if (rst) begin tg <= ps2_key[10]; key <= 5'd0; kpg <= 3'd0; ks <= 1'b0; sv_q <= 1'b1; save_req <= 1'b0; held_q <= 5'h1f; step_valid <= 1'b0; bank_next <= 1'b0; tmr <= 26'd0; reps <= 7'd0; end
	end
endmodule
