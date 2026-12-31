// Front panel of the Microwave on the computer keyboard: Shift = Play/Shift, F1-F4 = Store, Recall, Compare, Undo (without Shift: pages of oscillators, filters, envelopes, multi),
// F5, U = Utility (global pages), O = Osc 2 Sync, F = Filter Amplifier (which envelope the
// envelope dials of the XT edit), G = Glide Active, 1-4 / Q W E R = the dials below the display up / down, 5 / T = the big dial. Held dial keys repeat after 0.4 s, 30 steps per second.
// The program steps (arrow keys, gamepad, OSD) turn the big dial in multi mode, and by single steps where the firmware waits for the dial: in the menu of Shift + Utility (dumps,
// Randomize, Init Sound) and in the question of Shift + Store (what to store; the place is dial 4). Else they go on as program changes.
module mw_panel #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk,
	input  logic        off,                  // reset, demo song or OSD: everything released
	input  logic [10:0] ps2_key,              // [10] toggles with every event, [9] pressed, [8] extended, [7:0] code
	output logic [9:0]  buttons,              // Play Store Recall Compare Undo Utility - Glide FilterAmplifier Sync
	output logic [7:0]  enc [4],              // movements for the next look of the firmware
	input  logic [3:0]  enc_taken,
	input  logic        step_valid, multi_mode,
	input  logic [7:0]  step,                 // signed
	input  logic [39:0] title,                // characters 0-4 of the display
	output logic        prog_valid,           // program change by "step"
	output logic        turn_valid,           // big dial, one clock pulse per step
	output logic [7:0]  turn                  // signed
);
	logic       tg, u; logic [1:0] sh; logic [5:1] fk; logic [2:0] sw;
	logic [4:0] up, dn, up_q, dn_q;
	logic signed [7:0] pend [4];
	logic [25:0] tmr;
	wire  [4:0] act = up ^ dn;                // both: no movement
	wire        fresh = |((up & ~up_q) | (dn & ~dn_q));
	wire        again = tmr == 26'd0 && |act;
	logic       ask;
	always_ff @(posedge clk) ask <= (title[39:24] == "  " && (title[23:16] == "D" || title[23:16] == "R" || title[23:16] == "I")) || title == " Stor";
	assign prog_valid = step_valid && !multi_mode && !ask;
	assign buttons = {sw, 1'b0, u | fk[5], fk[4:1], |sh};
	always_ff @(posedge clk) begin
		tg <= ps2_key[10]; up_q <= up; dn_q <= dn; turn_valid <= 1'b0;
		if (tg != ps2_key[10] && !ps2_key[8]) case (ps2_key[7:0])
			8'h12: sh[0] <= ps2_key[9]; 8'h59: sh[1] <= ps2_key[9]; 8'h3c: u <= ps2_key[9];
			8'h05: fk[1] <= ps2_key[9]; 8'h06: fk[2] <= ps2_key[9]; 8'h04: fk[3] <= ps2_key[9]; 8'h0c: fk[4] <= ps2_key[9]; 8'h03: fk[5] <= ps2_key[9]; 8'h34: sw[0] <= ps2_key[9]; 8'h2b: sw[1] <= ps2_key[9]; 8'h44: sw[2] <= ps2_key[9];
			8'h16: up[0] <= ps2_key[9]; 8'h1e: up[1] <= ps2_key[9]; 8'h26: up[2] <= ps2_key[9]; 8'h25: up[3] <= ps2_key[9]; 8'h2e: up[4] <= ps2_key[9];
			8'h15: dn[0] <= ps2_key[9]; 8'h1d: dn[1] <= ps2_key[9]; 8'h24: dn[2] <= ps2_key[9]; 8'h2d: dn[3] <= ps2_key[9]; 8'h2c: dn[4] <= ps2_key[9];
			default: ;
		endcase
		if (fresh) tmr <= 26'(CLK_HZ / 5 * 2); else if (again) tmr <= 26'(CLK_HZ / 30); else if (tmr != 26'd0) tmr <= tmr - 26'd1;
		for (int i = 0; i < 4; i++) begin
			logic s; logic signed [7:0] d;
			s = act[i] && (again || (fresh && ((up[i] & ~up_q[i]) | (dn[i] & ~dn_q[i]))));
			d = !s ? 8'sd0 : up[i] ? 8'sd1 : -8'sd1;
			// a movement changes only right after it was read
			if (enc_taken[i]) begin enc[i] <= pend[i]; pend[i] <= d; end
			else if (!(pend[i] == 8'sd100 && d == 8'sd1) && !(pend[i] == -8'sd100 && d == -8'sd1)) pend[i] <= pend[i] + d;
		end
		if (act[4] && (again || (fresh && ((up[4] & ~up_q[4]) | (dn[4] & ~dn_q[4]))))) begin turn_valid <= 1'b1; turn <= up[4] ? 8'd1 : 8'hff; end
		if (step_valid && (multi_mode || ask)) begin turn_valid <= 1'b1; turn <= !ask ? step : step[7] ? 8'hff : 8'd1; end
		if (off) begin
			tg <= ps2_key[10]; sh <= 2'd0; u <= 1'b0; fk <= 5'd0; sw <= 3'd0; up <= 5'd0; dn <= 5'd0; up_q <= 5'd0; dn_q <= 5'd0; tmr <= 26'd0;
			for (int i = 0; i < 4; i++) begin enc[i] <= 8'd0; pend[i] <= 8'sd0; end
		end
	end
endmodule
