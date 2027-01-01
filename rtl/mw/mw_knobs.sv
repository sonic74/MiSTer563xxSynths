// Knob modes for the Microwave core (as rtl/knob.sv of the Virus core): controller values from the MIDI input on the sound's channel are
// replaced so that the parameter does not jump. The parameter values come from the single dump of the edit buffer, which is requested after
// every program change or bank select that reaches the firmware (and taken out of the MIDI output); controller changes are kept in it.
// Mode 0 needs no values, so nothing is requested (the firmware shows "[Dumping Sound ...]" each time); leaving mode 0 requests them.
module mw_knobs (
	input  logic        clk, rst,
	input  logic [1:0]  mode,                  // 0 direct, 1 no jump, 2 relative 1/127, 3 relative 65/63
	input  logic [3:0]  channel,
	// MIDI from the UART -> to the merger
	input  logic        in_valid,
	input  logic [7:0]  in_data,
	output logic        out_valid,
	output logic [7:0]  out_data,
	// what the firmware gets (after the merger): program changes
	input  logic        fw_valid,
	input  logic [7:0]  fw_data,
	// MIDI output of the firmware -> UART
	input  logic        tx_in_valid,
	input  logic [7:0]  tx_in_data,
	output logic        tx_valid,
	output logic [7:0]  tx_data,
	// dump request (a message for the merger)
	output logic        req,
	// for mw_save: request a dump now, and the bytes of every requested dump
	input  logic        dump_now,
	output logic        cap_valid, cap_done,
	output logic [8:0]  cap_i,
	output logic [7:0]  cap_data,
	input  logic        req_ack
);
	`include "mw_cc_tab.svh"
	// Edit buffer: parameter values, in block RAM. One write port: the dump first, a controller waits for a free clock (MIDI bytes are
	// thousands of clocks apart). The value for a knob is ready 3 clocks after
	// kn_start, when knob.sv takes it.
	(* ramstyle = "M10K, no_rw_check" *) logic [6:0] eb [256];
	logic [6:0] eb_q;
	logic       cw; logic [7:0] cw_i; logic [6:0] cw_v;
	logic        dump_w, want_clr;
	logic [7:0]  dump_i; logic [6:0] dump_v;
	initial for (int i = 0; i < 256; i++) eb[i] = 7'd0;

	//------------------------------------------------------------------------------------------------
	// input: CC on the channel -> knob
	//------------------------------------------------------------------------------------------------
	logic [7:0]  rs;                           // running status
	logic        pos, sx;                      // second data byte next, inside SysEx
	logic [6:0]  ccn;
	logic        kn_start, kn_done, busy;
	logic [6:0]  kn_res, kn_cur, kn_max, kn_val, kn_min;
	logic        kn_rd;
	always_ff @(posedge clk) begin
		eb_q <= eb[kn_idx]; kn_rd <= kn_start;
		if (kn_rd) kn_cur <= (eb_q > kn_min) ? eb_q - kn_min : 7'd0;      // held: knob.sv needs it again at the end
		if (dump_w || cw) eb[dump_w ? dump_i : cw_i] <= dump_w ? dump_v : cw_v;
	end
	logic [7:0]  kn_idx;
	knob knob (.clk, .rst, .mode, .start(kn_start), .num(ccn), .val(kn_val), .cur(kn_cur), .max(kn_max), .done(kn_done), .result(kn_res));
	always_ff @(posedge clk) begin
		out_valid <= 1'b0; kn_start <= 1'b0;
		if (!dump_w) cw <= 1'b0;
		if (in_valid && !busy) begin
			logic hold;
			hold = 1'b0;
			if (in_data >= 8'hf8) ;
			else if (in_data == 8'hf0) sx <= 1'b1;
			else if (in_data == 8'hf7) sx <= 1'b0;
			else if (in_data >= 8'h80) begin rs <= in_data; pos <= 1'b0; if (in_data >= 8'hf0) rs <= 8'd0; end
			else if (!sx && rs == {4'hb, channel}) begin
				if (!pos) begin ccn <= in_data[6:0]; pos <= 1'b1; end
				else begin
					logic [22:0] p;
					p = cc_par(ccn);
					pos <= 1'b0;
					if (p[22]) begin
						kn_idx <= p[21:14]; kn_min <= p[13:7];
						if (mode == 2'd0) begin cw <= 1'b1; cw_i <= p[21:14]; cw_v <= in_data[6:0]; end
						else begin
							hold = 1'b1; busy <= 1'b1; kn_start <= 1'b1; kn_val <= in_data[6:0];
							kn_max <= p[6:0] - p[13:7];
						end
					end
				end
			end else if (!sx && rs[7:4] != 4'hc && rs[7:4] != 4'hd && rs != 8'd0) pos <= !pos;
			if (!hold) begin out_valid <= 1'b1; out_data <= in_data; end
		end
		if (busy && kn_done) begin
			logic [6:0] v;
			v = kn_res + kn_min;
			busy <= 1'b0; out_valid <= 1'b1; out_data <= {1'b0, v}; cw <= 1'b1; cw_i <= kn_idx; cw_v <= v;
		end
		if (rst) begin rs <= 8'd0; pos <= 1'b0; sx <= 1'b0; busy <= 1'b0; cw <= 1'b0; end
	end

	//------------------------------------------------------------------------------------------------
	// program change / bank select that the firmware gets, or mode 0 left -> request the edit buffer
	//------------------------------------------------------------------------------------------------
	logic [7:0] frs; logic fpos, want, req_q;
	logic [24:0] dly;                          // the request waits a little after the change
	logic [28:0] boot;                         // first request 5 s after the start (the firmware has started, the mode was sent)
	logic direct_q, up;                        // mode was 0; the first 5 s are over
	logic [26:0] wto;                          // no answer within a second: give up
	always_ff @(posedge clk) begin
		if (fw_valid) begin
			if (fw_data >= 8'h80 && fw_data < 8'hf8) begin frs <= fw_data; fpos <= 1'b0; end
			else if (fw_data < 8'h80) begin
				if (frs == {4'hc, channel}) begin req_q <= 1'b1; dly <= 25'd0; end
				else if (frs == {4'hb, channel}) begin
					if (!fpos && fw_data == 8'd32) req_q <= 1'b1;
					fpos <= !fpos;
				end
			end
		end
		if (req_q && !req) begin dly <= dly + 25'd1; if (dly == 25'd7_200_000) begin req <= 1'b1; req_q <= 1'b0; end end   // 100 ms
		if (boot != 29'h1fffffff) begin boot <= boot + 29'd1; if (boot == 29'd360_000_000) begin up <= 1'b1; req_q <= 1'b1; dly <= 25'd0; end end
		direct_q <= mode == 2'd0;
		if (direct_q && up) begin req_q <= 1'b1; dly <= 25'd0; end
		if (mode == 2'd0) req_q <= 1'b0;
		if (dump_now) req <= 1'b1;
		if (req_ack) begin req <= 1'b0; want <= 1'b1; wto <= 27'd0; end
		if (want) begin wto <= wto + 27'd1; if (wto == 27'd72_000_000) want <= 1'b0; end
		if (want_clr) want <= 1'b0;
		if (rst) begin frs <= 8'd0; fpos <= 1'b0; req <= 1'b0; req_q <= 1'b0; dly <= 25'd0; want <= 1'b0; boot <= 29'd0; up <= 1'b0; direct_q <= 1'b0; end
	end

	//------------------------------------------------------------------------------------------------
	// MIDI output: the requested dump goes into the edit buffer, not out
	//------------------------------------------------------------------------------------------------
	logic        insx, mine;
	logic [8:0]  bi;                           // byte index within the SysEx
	logic        ours;                         // header matched: single dump of the edit buffer
	always_ff @(posedge clk) begin
		tx_valid <= 1'b0; dump_w <= 1'b0; want_clr <= 1'b0; cap_valid <= 1'b0; cap_done <= 1'b0;
		if (tx_in_valid) begin
			logic drop;
			drop = 1'b0;
			if (tx_in_data == 8'hf0) begin insx <= 1'b1; bi <= 9'd1; mine <= want; ours <= 1'b1; drop = want; end
			else if (insx) begin
				drop = mine;
				if (mine) begin cap_valid <= 1'b1; cap_i <= bi; cap_data <= tx_in_data; cap_done <= tx_in_data == 8'hf7 && ours && bi == 9'd264; end
				bi <= bi + 9'd1;
				if (tx_in_data == 8'hf7) begin insx <= 1'b0; if (mine) want_clr <= 1'b1; end
				else if (bi < 9'd7) begin
					case (bi)
						9'd1: if (tx_in_data != 8'h3e) ours <= 1'b0;
						9'd2: if (tx_in_data != 8'h0e) ours <= 1'b0;
						9'd4: if (tx_in_data != 8'h10) ours <= 1'b0;
						9'd5: if (tx_in_data != 8'h20) ours <= 1'b0;
						default: ;
					endcase
				end else if (bi < 9'd263 && ours && mine) begin dump_w <= 1'b1; dump_i <= 8'(bi - 9'd7); dump_v <= tx_in_data[6:0]; end
			end
			if (!drop) begin tx_valid <= 1'b1; tx_data <= tx_in_data; end
		end
		if (rst) begin insx <= 1'b0; mine <= 1'b0; ours <= 1'b0; end
	end
endmodule
