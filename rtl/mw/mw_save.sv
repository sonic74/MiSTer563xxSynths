// "Save sound" of the Microwave core: asks the firmware for the edit buffer and sends it back as a dump for the program it belongs to, as an
// editor on a computer would do. The firmware then writes it into its flash (mw_flash.sv). Which program that is comes from the firmware
// too: it shows "[Dumping Sound A005]" for the request (counted from 0). Given up if a program change gets in between.
module mw_save #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk, rst,
	input  logic        start,
	input  logic        multi,                 // only single sounds
	output logic        dump_now,
	input  logic        cap_valid, cap_done,
	input  logic [8:0]  cap_i,
	input  logic [7:0]  cap_data,
	input  logic [55:0] lcd_loc,
	input  logic        fw_valid,              // MIDI to the firmware
	input  logic [7:0]  fw_data,
	output logic        lg_req,
	output logic [7:0]  lg_data,
	output logic        lg_last,
	input  logic        lg_next,
	output logic        ev_multi, ev_fail, ev_sent
);
	enum logic [2:0] { IDLE, WAITD, WAITL, FIRST, SEND } st;
	(* ramstyle = "M10K, no_rw_check" *) logic [7:0] mem [512];
	logic [8:0]  i; logic [7:0] q; logic [27:0] t; logic bank; logic [6:0] prog; logic bsel;
	always_ff @(posedge clk) begin if (cap_valid && st == WAITD) mem[cap_i] <= cap_data; q <= mem[i]; end
	wire [3:0] d2 = lcd_loc[27:24], d1 = lcd_loc[19:16], d0 = lcd_loc[11:8];
	wire [9:0] num = d2 * 10'd100 + d1 * 10'd10 + d0;
	function automatic logic dig(input logic [7:0] c); dig = c >= "0" && c <= "9"; endfunction
	wire loc_ok = lcd_loc[55:40] == "[D" && lcd_loc[7:0] == "]" && (lcd_loc[39:32] == "A" || lcd_loc[39:32] == "B")
	           && dig(lcd_loc[31:24]) && dig(lcd_loc[23:16]) && dig(lcd_loc[15:8]) && num < 10'd128;
	assign lg_last = i == 9'd264;
	assign lg_data = i == 9'd0 ? 8'hf0 : i == 9'd5 ? {7'd0, bank} : i == 9'd6 ? {1'b0, prog} : q;      // the checksum covers only the parameters
	always_ff @(posedge clk) begin
		{dump_now, ev_multi, ev_fail, ev_sent} <= '0;
		t <= t + 28'd1;
		if (fw_valid) bsel <= fw_data[7:4] == 4'hb;
		case (st)
			IDLE: begin i <= 9'd0; t <= 28'd0; lg_req <= 1'b0; if (start) begin if (multi) ev_multi <= 1'b1; else begin dump_now <= 1'b1; st <= WAITD; end end end
			WAITD: if (cap_done) begin st <= WAITL; t <= 28'd0; end
			WAITL: if (t == 28'(CLK_HZ / 7)) begin                                                  // the display is written piece by piece
				bank <= lcd_loc[33]; prog <= num[6:0];                                              // "A" = $41, "B" = $42
				if (loc_ok) begin st <= FIRST; lg_req <= 1'b1; end else begin ev_fail <= 1'b1; st <= IDLE; end
			end
			FIRST, SEND: if (lg_next) begin
				lg_req <= 1'b0; st <= SEND; i <= i + 9'd1;
				if (lg_last) begin ev_sent <= 1'b1; st <= IDLE; end
			end
			default: st <= IDLE;
		endcase
		if (st == WAITD && t == 28'(CLK_HZ * 2)) begin ev_fail <= 1'b1; st <= IDLE; end
		// another program or bank: the dump and the display may not belong together any more
		if ((st == WAITD || st == WAITL || st == FIRST) && fw_valid && (fw_data[7:4] == 4'hc || (bsel && fw_data == 8'd32))) begin ev_fail <= 1'b1; lg_req <= 1'b0; st <= IDLE; end
		if (rst) begin st <= IDLE; lg_req <= 1'b0; bsel <= 1'b0; end
	end
endmodule
