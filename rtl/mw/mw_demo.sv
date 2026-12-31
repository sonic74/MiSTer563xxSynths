// Demo song of the original firmware ("Demo Song by Holger Steinbrink"), as one would start it on the front panel: hold Play and press Power = demo
// mode, multi mode, then the big dial to multi 003. The dial is accelerated by the firmware, so single steps are made until the display shows 003;
// the song starts when 003 is reached by turning. End: Play + Power again, then the mode and the program from before are sent.
// Ends by itself with the song, and with every program or mode change (other).
// Outside of the demo mode the dial selects the multis: turn_valid adds steps, the firmware gets them with its next look at the dial.
module mw_demo #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk, rst,
	input  logic        ready,                // the firmware has started
	input  logic        toggle,               // one clock pulses
	input  logic        other,
	input  logic        multi_mode,           // mode to return to
	input  logic        turn_valid,           // one clock pulse: turn the dial by this many steps
	input  logic [7:0]  turn,                 // signed
	input  logic [31:0] lcd,                  // characters 2, 14, 15, 16: "D002" of "  Demo Multi  002"
	output logic        on,
	output logic [6:0]  buttons,
	output logic [7:0]  dial,
	input  logic        dial_taken,
	output logic        single, multi, prog   // one clock pulses: mode message, program change with the current number
);
	typedef enum logic [3:0] {IDLE, KEY1, KEY2, KEY3, KEY4, MODE, TURN, PLAY, BACK, SEL} st_t;
	st_t        st;
	logic [6:0] ms;                           // time in units of 10 ms
	logic [$clog2(CLK_HZ / 100)-1:0] pre;
	logic       leave, moved, title;
	logic [7:0] tries;
	logic signed [7:0] pend;                  // steps that wait, so that the dial changes only right after it was read
	wire signed [8:0] sum = 9'(pend) + 9'(signed'(turn));
	wire        isnum = lcd[31:24] == "D" && lcd[23:20] == 4'h3 && lcd[15:12] == 4'h3 && lcd[7:4] == 4'h3;
	wire        at3   = lcd[23:0] == "003";
	wire        above = lcd[19:16] != 4'd0 || lcd[11:8] != 4'd0 || lcd[3:0] > 4'd3;
	wire        tick  = pre == 0;
	wire        go    = tick && ms == 7'd0;
	assign on = st != IDLE;
	always_ff @(posedge clk) begin
		single <= 1'b0; multi <= 1'b0; prog <= 1'b0;
		pre <= tick ? ($clog2(CLK_HZ / 100))'(CLK_HZ / 100 - 1) : pre - 1'd1;
		if (tick && ms != 7'd0) ms <= ms - 7'd1;
		if (dial_taken) dial <= 8'd0;
		if (on || !ready) pend <= 8'sd0;
		else begin
			if (dial_taken) begin dial <= pend; pend <= turn_valid ? signed'(turn) : 8'sd0; end
			else if (turn_valid) pend <= sum > 9'sd100 ? 8'sd100 : sum < -9'sd100 ? -8'sd100 : 8'(sum);
		end
		if (on && st < BACK && !leave && (toggle || other)) begin leave <= 1'b1; if (st == PLAY || st == TURN) ms <= 7'd0; end
		case (st)
			IDLE: if (toggle && ready) begin st <= KEY1; leave <= 1'b0; moved <= 1'b0; title <= 1'b0; tries <= 8'd0; ms <= 7'd15; buttons <= 7'b0000001; end
			KEY1: if (go) begin st <= KEY2; ms <= 7'd15; buttons <= 7'b1000001; end
			KEY2: if (go) begin st <= KEY3; ms <= 7'd15; buttons <= 7'b0000001; end
			KEY3: if (go) begin st <= KEY4; ms <= 7'd50; buttons <= 7'd0; end
			// KEY4..: "leave" with tries = 255 means that the demo mode was just switched off
			KEY4: if (go) begin
				if (tries == 8'hff) begin st <= BACK; single <= !multi_mode; multi <= multi_mode; ms <= 7'd50; end
				else begin st <= MODE; multi <= 1'b1; ms <= 7'd100; end
			end
			MODE: if (go) st <= TURN;
			TURN: if (go) begin
				ms <= 7'd70;
				if (leave || tries == 8'd200) begin st <= KEY1; tries <= 8'hff; leave <= 1'b1; ms <= 7'd15; buttons <= 7'b0000001; end
				else if (moved && lcd[31:24] == "a") st <= PLAY;                 // the title is shown
				else begin
					tries <= tries + 8'd1;
					if (isnum && !(at3 && moved)) begin dial <= (at3 || above) ? 8'hff : 8'd1; moved <= 1'b1; end
				end
			end
			PLAY: begin
				if (lcd[31:24] == "a") title <= 1'b1;
				if (go) begin
					ms <= 7'd100;
					if (leave || (title && isnum)) begin st <= KEY1; tries <= 8'hff; leave <= 1'b1; ms <= 7'd15; buttons <= 7'b0000001; end
				end
			end
			BACK: if (go) begin st <= SEL; prog <= !multi_mode; ms <= 7'd20; end
			SEL: if (go) st <= IDLE;
			default: st <= IDLE;
		endcase
		if (rst) begin st <= IDLE; ms <= 7'd0; pre <= '0; buttons <= 7'd0; dial <= 8'd0; pend <= 8'sd0; leave <= 1'b0; moved <= 1'b0; title <= 1'b0; tries <= 8'd0; end
	end
endmodule
