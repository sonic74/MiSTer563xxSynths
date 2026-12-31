// Virus A host controller: does the job of the front panel microcontroller for the DSP in single and multi mode.
//  - loads the DSP boot code, streams the operating system through the host port
//  - sends the start-up settings and the selected single, waits until the DSP has taken it
//  - forwards MIDI (the DSP firmware interprets notes and controllers itself), handles program and bank change
//  - multi mode: loads the multi and the sounds of its 16 parts, program and bank changes go to the parts on that MIDI channel
//  - plays the demo song of the original (a multi, 15 sounds, events with delays), if the ROM image contains it
//  - sends active sensing: the firmware kills all voices when it sees no MIDI for about a second
// ROM image: little endian 32 bit words, one 24 bit DSP word each
//   word 0      magic "VIRA"         word 1  number of boot words     word 2  boot load address
//   word 3      number of command stream words                        word 4  number of single banks
//   word 5      demo song, bytes (0 = none)                           word 6  its place (word number), 3 bytes per word
//   word 7      place of the 128 multis, 86 words each                word 8  their number (0 = none)
//   0x00400     boot code            0x00800 command stream           0x10000 singles, 128 words each (86 used)
module virus_host #(parameter int CLK_HZ = 72_000_000) (
	input  logic        clk,
	input  logic        rst,             // also while the ROM is being (re)loaded

	// ROM read port, address in 32 bit words
	output logic        rom_req,         // held until rom_ack
	output logic [17:0] rom_addr,
	input  logic        rom_ack,
	input  logic [23:0] rom_data,
	output logic        sx_req,          // sounds received by MIDI: byte writes
	output logic [19:0] sx_addr,
	output logic [7:0]  sx_data,
	input  logic        sx_ack,

	// DSP
	output logic        dsp_rst,
	output logic [23:0] dsp_reset_pc,
	output logic        h_we,
	output logic [23:0] h_addr,
	output logic [23:0] h_wdata,
	output logic        rx_wr,
	output logic [24:0] rx_data,
	input  logic        rx_full,
	output logic        tx_rd,
	input  logic [23:0] tx_data,
	input  logic        tx_empty,
	input  logic        frame,           // audio frame strobe

	// MIDI in
	input  logic [7:0]  midi_data,
	input  logic        midi_valid,
	input  logic [4:0]  midi_channel,    // 0 = omni, 1..16

	// program selection by buttons: relative step
	input  logic        step_valid,
	input  logic [7:0]  step,
	input  logic        bank_next,
	// user sounds loaded from a file: banks C and up
	input  logic [10:0] user_count,
	input  logic        user_loaded,
	// personal sounds, bank U: program numbers from 1280, see sound_bank.sv
	output logic        eb_wr,
	output logic [7:0]  eb_addr, eb_data,
	output logic [7:0]  eb_raddr,
	input  logic        midi_out, send_req,  // send every new sound / send the current one now
	output logic        midi_tx,
	input  logic [7:0]  eb_q,
	input  logic [1:0]  knob_mode,       // see knob.sv, 0 = controllers set the value directly
	input  logic        save_req,
	input  logic        demo_req,        // demo song on / off
	output logic        demo,
	input  logic        multi_mode,      // 0 single, 1 multi (if the ROM image contains the multis)
	output logic        multi,           // multi mode selected
	output logic [7:0]  multi_no,        // from 128: personal multis
	// personal multis: a second sound_bank with its own edit buffer (mb)
	output logic        mb_wr,
	output logic [7:0]  mb_addr, mb_data,
	output logic [7:0]  mb_raddr,
	input  logic [7:0]  mb_q,
	output logic        msave, msave_new,
	output logic [6:0]  msave_slot,
	input  logic        mbank_busy, msave_copied, msave_done, msave_done_new,
	input  logic [2:0]  msave_result,
	input  logic [6:0]  msaved_slot,
	input  logic [15:0] msave_digits,
	input  logic [7:0]  mmy_count,
	output logic        medited,
	// editing: the program buttons change a value of this part
	input  logic [4:0]  edit_part,       // 0 = off, 1-16
	input  logic [2:0]  edit_val,        // 0 sound, 1 volume, 2 MIDI channel, 3 low key, 4 high key, 5 transpose, 6 detune, 7 on/off
	output logic        ed_on,
	output logic [10:0] ed_no,           // sound of the part
	output logic [79:0] ed_name,
	output logic [6:0]  ed_cur,
	output logic        save, save_new,
	output logic [6:0]  save_slot,
	input  logic        bank_busy, save_copied, save_done, save_done_new,
	input  logic [2:0]  save_result,
	input  logic [6:0]  saved_slot,
	input  logic [15:0] save_digits,
	input  logic [7:0]  my_count,
	output logic [10:0] program_no,      // bank * 128 + program
	output logic        edited,          // changed since it was loaded or saved
	output logic [79:0] program_name,    // 10 characters, first one in the upper bits
	output logic [7:0]  program_ver,     // version byte: 0-5 Virus A systems, 6 B, 7 C, 8 and up TI
	output logic        cc_valid,        // controller received on the selected channel, for the display
	output logic [6:0]  cc_num, cc_val,
	output logic        running,
	output logic        rom_bad
);
	//------------------------------------------------------------------------------------------
	// MIDI parser: complete channel messages and real time bytes -> event FIFO {len, a, b, c}
	//------------------------------------------------------------------------------------------
	logic [25:0] ev_mem [256];
	logic [7:0]  ev_wp, ev_rp;
	logic [25:0] ev_q;
	logic        ev_ok;                  // ev_q valid
	logic [7:0]  st, d1;
	logic        have1, chan_ok;
	wire         ev_full = (ev_wp + 8'd1) == ev_rp;
	wire         one_data = (st[7:5] == 3'b110);        // Cn, Dn
	logic        multi_act;              // the DSP is in multi mode: it needs the MIDI channels
	wire  [3:0]  chan_out = multi_act ? st[3:0] : 4'd0;
	logic        ev_push;
	logic [25:0] ev_new;
	logic        sxe_req, sxe_ack; logic [23:0] sxe;
	sysex_in sysex_in (.clk, .rst, .valid(midi_valid), .data(midi_data), .user_count, .have_multi, .multi_at, .mem_req(sx_req), .mem_addr(sx_addr), .mem_data(sx_data), .mem_ack(sx_ack),
		.ev_req(sxe_req), .ev(sxe), .ev_ack(sxe_ack));
	assign sxe_ack = sxe_req && !midi_valid && !ev_full;
	always_comb begin
		ev_push = 1'b0; ev_new = 26'd0;
		chan_ok = multi_act || (midi_channel == 5'd0) || (st[3:0] == midi_channel[3:0] - 4'd1);
		if (midi_valid) begin
			if (midi_data >= 8'hf8) begin
				ev_push = (midi_data == 8'hf8) || (midi_data == 8'hfa) || (midi_data == 8'hfb) || (midi_data == 8'hfc);
				ev_new = {2'd1, midi_data, 16'd0};
			end else if (!midi_data[7] && st[7] && chan_ok) begin
				if (one_data) begin ev_push = 1'b1; ev_new = {2'd2, st[7:4], chan_out, midi_data, 8'd0}; end
				else if (have1) begin ev_push = 1'b1; ev_new = {2'd3, st[7:4], chan_out, d1, midi_data}; end
			end
		end else if (sxe_req) begin ev_push = 1'b1; ev_new = {2'd0, sxe}; end              // length 0: SysEx, see sysex_in.sv
	end
	logic ev_pop;
	always_ff @(posedge clk) begin
		if (midi_valid && midi_data < 8'hf8) begin
			if (midi_data[7]) begin st <= (midi_data < 8'hf0) ? midi_data : 8'd0; have1 <= 1'b0; end   // system common / sysex: ignored
			else if (!one_data) begin d1 <= midi_data; have1 <= !have1; end
		end
		if (ev_push && !ev_full) begin ev_mem[ev_wp] <= ev_new; ev_wp <= ev_wp + 8'd1; end
		ev_q <= ev_mem[ev_rp];
		ev_ok <= (ev_rp != ev_wp) && !ev_pop;
		if (ev_pop) ev_rp <= ev_rp + 8'd1;
		if (rst) begin st <= 8'd0; have1 <= 1'b0; ev_wp <= 8'd0; ev_rp <= 8'd0; ev_ok <= 1'b0; end
	end

	//------------------------------------------------------------------------------------------
	// words from the DSP: only the confirmation of a preset is of interest ($F400F4 + 86 words)
	//------------------------------------------------------------------------------------------
	logic [6:0] tx_left;
	logic       preset_taken;
	logic [1:0] sc; logic put_v, cc_v;
	always_ff @(posedge clk) begin
		preset_taken <= 1'b0;
		if (tx_rd) begin
			if (tx_left != 7'd0) begin tx_left <= tx_left - 7'd1; preset_taken <= (tx_left == 7'd1); end
			else if (tx_data == 24'hf400f4) tx_left <= 7'd86;
		end
		if (dsp_rst) tx_left <= 7'd0;
	end

	//------------------------------------------------------------------------------------------
	// main sequence
	//------------------------------------------------------------------------------------------
	typedef enum logic [5:0] {
		S_HDR, S_HDRW, S_BOOT, S_BOOTW, S_START, S_STRM, S_STRMW, S_STRMP, S_SETTLE, S_INIT, S_INIT2, S_PAUSE, S_MODE,
		S_PROG, S_PROG2, S_PROG3, S_PGET, S_PGETW, S_PPUT, S_PWAIT, S_IDLE, S_EV, S_EVB, S_SENSE, S_SAVE, S_KNOB, S_BAD,
		D_BYTE, D_BYTEW, D_START, D_NEXT, D_STAT, D_RAWF, D_RAW, D_MSG, D_DELAY, D_ADD, D_WAIT, D_OFF, D_TAIL, D_MODE, D_MODE2, D_MODE3, M_PROG, M_PART, X_PART, X_PAR, X_PAR2, X_PAR3, E_SET, E_NAME, E_NAMEW, S_MSAVE
	} state_t;
	state_t      state;
	logic [15:0] idx, n_boot, n_strm;
	logic [23:0] boot_addr;
	logic [15:0] fcnt;
	logic [3:0]  k;
	logic [1:0]  flags;
	logic [23:0] word;
	logic [1:0]  len;
	// demo song: byte stream from the ROM image, messages as they are sent to the DSP, each followed by a delay in ticks. $F1 low high = reload value
	// of the panel processor's timer (1 us): 4630 us = 1/24 of a sixteenth note at 135 BPM
	state_t      d_ret, d_next;          // where to go with the next byte / after a message
	logic [15:0] n_song, d_left; logic [17:0] song_at, d_addr;
	logic [23:0] d_word; logic [1:0] d_have, d_n, d_len; logic [7:0] d_byte;
	logic [15:0] d_per, d_us; logic [6:0] d_pre; logic signed [10:0] d_ahead; logic d_stop, d_req;
	logic        d_on;                   // messages are sent by one of the D_ states
	// multi mode. kind of the preset being sent: 0 single, 1 single for a part, 2 multi
	logic [17:0] multi_at, src; logic [23:0] hdr; logic [1:0] kind; logic [7:0] ld_ver; logic have_multi;
	logic [7:0]  multi_ld; logic [15:0] todo; logic [3:0] part; logic sw_tx;
	logic [3:0]  p_bank [16]; logic [6:0] p_prog [16]; logic [3:0] p_chan [16]; logic [7:0] p_fl [16];   // p_fl: switches, bit 0 part on, bit 6 program change enabled
	logic        multi_sel, mode_q;      // the OSD's play mode, or what was received last
	assign multi = multi_sel && have_multi;
	logic        x_eb, m_eb;             // sound / multi comes from the edit buffer slot of a received dump
	localparam logic [17:0] SLOTS = 18'h3c000;
	wire         ev_sx = (ev_q[25:24] == 2'd0);
	// parameter changes of the sound in single mode go into the edit buffer, too: page A at the controller number, page B 128 behind
	logic        px_v, ev_take;          // ev_take: the event at ev_q is handled in this clock
	assign px_v = (state == S_IDLE) && ev_take && !multi && ev_sx && ev_q[23] && !ev_q[22] && (ev_q[20:14] == 7'h40 || ev_q[20:14] == 7'd0) && (ev_q[21] || CC_STORED[ev_q[13:7]]);
	assign ev_take = (state == S_IDLE) && !d_req && (multi == multi_act) && (multi ? (multi_no == multi_ld && !reload && todo == 16'd0) : (program_no == loaded && !reload))
	                 && sc == 2'd0 && !put_v && !eb_wr && !save_pend && ev_ok && !ev_pop;
	always_comb begin part = 4'd0; for (int i = 15; i >= 0; i--) if (todo[i]) part = 4'(i); end     // first part whose sound has to be loaded
	wire [10:0]  part_no = {p_bank[part], p_prog[part]};
	wire         d_tick = (d_pre == 7'd0) && (d_us == 16'd0);
	logic [10:0] loaded;                 // program being sent / in the DSP, program_no is the selected one
	logic        reload;                 // new sound file
	logic [3:0]  midi_bank;              // bank select waits for the next program change
	logic [11:0] total, sum, nxt, lin, tot2;    // lin: position in the list A, B, loaded sounds, U
	logic [7:0]  stp; logic stp_v, bnk_v; logic save_pend, save_same;
	wire         in_u = (program_no >= 11'd1280);
	// multi editing
	logic        ed_pend, ed_nmok, msame, pb_v; logic [7:0] ed_step; logic [14:0] ed_key; logic [1:0] pb_c; logic [3:0] pb_p; logic [10:0] pb_no;
	wire  [3:0]  ep = 4'(edit_part - 5'd1);
	assign ed_on = multi && edit_part != 5'd0;
	logic [10:0] nav, ep_no;             // buttons start from this number: program or sound of the part
	always_ff @(posedge clk) begin ep_no <= {p_bank[ep], p_prog[ep]}; mb_raddr <= {4'd2 + ((edit_val == 3'd1) ? 4'd7 : (edit_val == 3'd2) ? 4'd2 : 4'(edit_val)), ep}; end
	assign ed_no = ep_no;
	assign nav = ed_on ? ep_no : program_no;
	wire         nav_u = (nav >= 11'd1280);
	assign ed_cur = (edit_val == 3'd7) ? {6'd0, p_fl[ep][0]} : mb_q[6:0];
	wire signed [9:0] ed_sum = $signed({3'b000, ed_cur}) + $signed({{2{ed_step[7]}}, ed_step});
	wire  [6:0]  ed_max = (edit_val == 3'd2) ? 7'd15 : (edit_val == 3'd7) ? 7'd1 : 7'd127;
	wire  [6:0]  ed_new = (ed_sum < 0) ? 7'd0 : (ed_sum > $signed({3'b000, ed_max})) ? ed_max : ed_sum[6:0];
	logic [6:0]  ed_par;
	always_comb case (edit_val)
		3'd1: ed_par = 7'd39; 3'd2: ed_par = 7'd34; 3'd3: ed_par = 7'd35; 3'd4: ed_par = 7'd36; 3'd5: ed_par = 7'd37; 3'd6: ed_par = 7'd38;
		default: ed_par = 7'd72;
	endcase
	// multi edit buffer: the multi as sent, parameter changes (as gearmulator's applyToMultiEditBuffer), sound numbers of the parts when they are loaded
	logic        mp_v; logic [7:0] mp_a, mp_d;
	wire  [6:0]  wpar = word[13:7]; wire [3:0] wprt = word[17:14];
	wire  [7:0]  fl_new = word[0] ? (p_fl[wprt] | (8'd1 << (wpar - 7'd72))) : (p_fl[wprt] & ~(8'd1 << (wpar - 7'd72)));
	wire         fl_v = word[22:21] == 2'd2 && word[20:18] == 3'd0 && wpar >= 7'd72 && wpar <= 7'd78 && wpar != 7'd76;
	always_comb begin
		mp_v = 1'b0; mp_a = 8'd0; mp_d = {1'b0, word[6:0]};
		case (word[22:21])
			2'd0: if (wpar == 7'd113) begin mp_v = (word[20:18] == 3'd0); mp_a = {4'd12, wprt}; end
				else if (wpar == 7'd112) begin mp_v = 1'b1; mp_a = 8'd16; end
				else if (wpar >= 7'd114 && wpar <= 7'd118) begin mp_v = 1'b1; mp_a = 8'(wpar - 7'd97); end
				else if (wpar == 7'd119) begin mp_v = 1'b1; mp_a = 8'd24; end
			2'd1: if (wpar == 7'd16) begin mp_v = 1'b1; mp_a = 8'd15; end
			2'd2: if (fl_v) begin mp_v = 1'b1; mp_a = {4'd15, wprt}; mp_d = fl_new; end
				else if (word[20:18] == 3'd0 && wpar >= 7'd34 && wpar <= 7'd41) begin mp_v = 1'b1; mp_a = {4'(wpar - 7'd30), wprt}; end
			default: ;
		endcase
		if (state != X_PAR || !multi) mp_v = 1'b0;
	end
	always_ff @(posedge clk) begin
		mb_wr <= 1'b0;
		if (eb_wr && kind == 2'd2 && !sw_tx) begin mb_wr <= 1'b1; mb_addr <= eb_addr; mb_data <= eb_data; end
		else if (mp_v) begin mb_wr <= 1'b1; mb_addr <= mp_a; mb_data <= mp_d; end
		else if (pb_c != 2'd0) begin mb_wr <= 1'b1; mb_addr <= {pb_c[0] ? 4'd2 : 4'd3, pb_p}; mb_data <= pb_c[0] ? {4'd0, pb_no[10:7]} : {1'b0, pb_no[6:0]}; end
		pb_c <= pb_v ? 2'd2 : (pb_c == 2'd2) ? 2'd1 : 2'd0;
	end
	logic [10:0] pc_no;
	always_comb begin
		cc_v = (state == S_IDLE) && !multi_act && ev_q[25:24] != 2'd0 && ev_ok && !ev_pop && (sc == 2'd0) && !put_v && (program_no == loaded) && !reload && !save_pend && (ev_q[23:20] == 4'hb) && CC_STORED[ev_q[14:8]] && (knob_mode == 2'd0);
		kn_wr = (state == S_KNOB) && kn_done;
		sum = {1'b0, 4'(nav[10:7] + 4'd1), nav[6:0]};
		if (bnk_v) begin
			if (nav_u) nxt = {5'd0, nav[6:0]};
			else if ({sum[11:7], 7'd0} < total) nxt = (sum >= total) ? total - 12'd1 : sum;
			else if (my_count != 8'd0) nxt = 12'd1280 + (({1'b0, nav[6:0]} < my_count) ? {5'd0, nav[6:0]} : {4'd0, my_count} - 12'd1);
			else nxt = {5'd0, nav[6:0]};
		end else begin
			nxt = lin + {{4{stp[7]}}, stp};
			nxt = nxt[11] ? nxt + tot2 : (nxt >= tot2) ? nxt - tot2 : nxt;
			if (nxt >= total) nxt = nxt - total + 12'd1280;
		end
		pc_no = {midi_bank, ev_q[14:8]};
	end
	always_ff @(posedge clk) begin
		total <= 12'd256 + {1'b0, user_count}; tot2 <= total + {4'd0, my_count};
		lin <= nav_u ? total + {5'd0, nav[6:0]} : {1'b0, nav};
		stp <= step; stp_v <= step_valid && running; bnk_v <= bank_next && running;
	end
	function automatic logic exists(input logic [10:0] p);
		exists = (p >= 11'd1280) ? ({1'b0, p} - 12'd1280 < {4'd0, my_count}) : ({1'b0, p} < total);
	endfunction
	// next multi: 128 of the ROM image, then the personal ones
	logic [7:0] mnxt;
	always_comb begin
		logic signed [10:0] m; m = $signed({3'd0, multi_no}) + $signed({{3{stp[7]}}, stp});
		if (m < 0) m = m + $signed({3'd0, mmy_count}) + 11'sd128; else if (m >= $signed({3'd0, mmy_count}) + 11'sd128) m = m - 11'sd128 - $signed({3'd0, mmy_count});
		mnxt = m[7:0];
	end
	`include "param_stored.svh"
	// edit buffer: sound as sent, replaced by the converted one the OS sends back, then the controllers
	logic [23:0] sw; logic [6:0] si;
	logic [6:0]  put_i;
	// knob modes: the message is replaced by one with the new value
	logic       kn_start, kn_done, kn_wr; logic [6:0] kn_new;
	// MIDI output. Dump requests of any kind (F0 00 20 33 01 <device> 30 <bank> <program> F7) are answered with the current sound
	logic [7:0] ss_addr; logic [3:0] rq; logic rq_hit, ss_send, ss_pc, by_midi, send_pend;
	always_ff @(posedge clk) begin
		rq_hit <= 1'b0;
		if (midi_valid && midi_data < 8'hf8) case (rq)
			4'd1: rq <= (midi_data == 8'h00) ? 4'd2 : 4'd0;
			4'd2: rq <= (midi_data == 8'h20) ? 4'd3 : 4'd0;
			4'd3: rq <= (midi_data == 8'h33) ? 4'd4 : 4'd0;
			4'd4: rq <= (midi_data == 8'h01) ? 4'd5 : 4'd0;
			4'd6: rq <= (midi_data == 8'h30) ? 4'd7 : 4'd0;
			4'd5, 4'd7, 4'd8: rq <= midi_data[7] ? 4'd0 : rq + 4'd1;
			4'd9: begin rq <= 4'd0; rq_hit <= (midi_data == 8'hf7); end
			default: rq <= 4'd0;
		endcase
		if (midi_valid && midi_data == 8'hf0) rq <= 4'd1;
		if (rst) rq <= 4'd0;
	end
	sound_send #(.CLK_HZ(CLK_HZ)) sound_send (.clk, .rst, .send(ss_send), .with_pc(ss_pc), .abort(state == S_PROG || multi_act), .program_no,
		.channel((midi_channel == 5'd0) ? 4'd0 : 4'(midi_channel - 5'd1)), .eb_addr(ss_addr), .eb_q, .eb_ok(state != S_KNOB && state != S_SAVE), .txd(midi_tx), .busy());
	assign eb_raddr = (state == S_KNOB) ? {1'b0, word[14:8]} : ss_addr;
	knob knob (.clk, .rst, .mode(knob_mode), .start(kn_start), .num(word[14:8]), .val(word[6:0]), .cur(eb_q[6:0]), .max(cc_max(word[14:8])), .done(kn_done), .result(kn_new));
	assign tx_rd = !tx_empty && !dsp_rst && (sc == 2'd0) && !put_v;
	wire  [9:0]  s_byte = {3'd0, si} * 10'd3 + {8'd0, 2'd3 - sc};
	always_ff @(posedge clk) begin
		eb_wr <= 1'b0;
		if (put_v) begin sw <= word; si <= put_i; sc <= 2'd3; sw_tx <= 1'b0; end
		else if (tx_rd && tx_left != 7'd0) begin sw <= tx_data; si <= 7'd86 - tx_left; sc <= 2'd3; sw_tx <= 1'b1; end
		else if (sc != 2'd0) begin
			eb_wr <= (s_byte < 10'd256); eb_addr <= s_byte[7:0]; eb_data <= sw[23:16]; sw <= {sw[15:0], 8'd0}; sc <= sc - 2'd1;
		end else if (kn_wr) begin eb_wr <= 1'b1; eb_addr <= {1'b0, word[14:8]}; eb_data <= {1'b0, kn_new};
		end else if (cc_v) begin eb_wr <= 1'b1; eb_addr <= {1'b0, ev_q[14:8]}; eb_data <= {1'b0, ev_q[6:0]}; end
		else if (px_v) begin eb_wr <= 1'b1; eb_addr <= {ev_q[21], ev_q[13:7]}; eb_data <= {1'b0, ev_q[6:0]}; end
		if (rst) begin sc <= 2'd0; eb_wr <= 1'b0; end
	end

	// start-up settings (page C: parameter, value), last entry selects single mode
	function automatic logic [15:0] init_cmd(input logic [2:0] i);
		case (i)
			3'd0: init_cmd = {8'h6a, 8'h01};    // MIDI clock receive on
			3'd1: init_cmd = {8'h7c, 8'h00};    // global channel
			3'd2: init_cmd = {8'h5e, 8'h01};    // controllers edit page A
			3'd3: init_cmd = {8'h5f, 8'h00};    // poly pressure does not edit page B
			3'd4: init_cmd = {8'h7f, 8'h7f};    // master volume
			3'd5: init_cmd = {8'h5c, 8'h40};    // master tune
			3'd6: init_cmd = {8'h5d, 8'h10};    // device id omni
			default: init_cmd = {8'h7a, 8'h00}; // play mode single
		endcase
	endfunction

	assign running = (state >= S_PROG) && (state != S_BAD);
	assign rom_bad = (state == S_BAD);
	assign dsp_reset_pc = boot_addr;

	always_ff @(posedge clk) begin
		h_we <= 1'b0; rx_wr <= 1'b0; ev_pop <= 1'b0; save <= 1'b0; msave <= 1'b0; pb_v <= 1'b0; cc_valid <= 1'b0; kn_start <= 1'b0;
		if (frame && fcnt != 16'hffff) fcnt <= fcnt + 16'd1;

		case (state)
			// ROM header
			S_HDR: begin rom_req <= 1'b1; rom_addr <= {14'd0, k}; state <= S_HDRW; end
			S_HDRW: if (rom_ack) begin
				rom_req <= 1'b0; k <= k + 4'd1; state <= S_HDR;
				case (k)
					4'd0: if (rom_data != 24'h524956) state <= S_BAD;
					4'd1: n_boot <= rom_data[15:0];
					4'd2: boot_addr <= rom_data;
					4'd3: n_strm <= rom_data[15:0];
					4'd4: ;
					4'd5: n_song <= rom_data[15:0];                                      // 0 in older images
					4'd6: song_at <= rom_data[17:0];
					4'd7: multi_at <= rom_data[17:0];
					default: begin have_multi <= (rom_data[7:0] == 8'd128); state <= S_BOOT; idx <= 16'd0; end
				endcase
			end
			// boot code into program memory
			S_BOOT: if (idx == n_boot) begin idx <= 16'd0; state <= S_START; end
				else begin rom_req <= 1'b1; rom_addr <= 18'h400 + idx; state <= S_BOOTW; end
			S_BOOTW: if (rom_ack) begin
				rom_req <= 1'b0; h_we <= 1'b1; h_addr <= boot_addr + idx; h_wdata <= rom_data; idx <= idx + 16'd1; state <= S_BOOT; end
			S_START: begin idx <= idx + 16'd1; if (idx == 16'd15) begin dsp_rst <= 1'b0; idx <= 16'd0; state <= S_STRM; end end
			// operating system
			S_STRM: begin fcnt <= 16'd0; if (idx == n_strm) state <= S_SETTLE;
				else begin rom_req <= 1'b1; rom_addr <= 18'h800 + idx; state <= S_STRMW; end end
			S_STRMW: if (rom_ack) begin rom_req <= 1'b0; word <= rom_data; state <= S_STRMP; end
			S_STRMP: if (!rx_full && !rx_wr) begin rx_wr <= 1'b1; rx_data <= {1'b0, word}; idx <= idx + 16'd1; state <= S_STRM; end
			// let the OS initialize, then send the settings
			S_SETTLE: if (fcnt >= 16'd2040) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd2}; flags <= 2'd2; k <= 4'd0; state <= S_INIT; end
			S_INIT: if (!rx_wr) begin rx_wr <= 1'b1; rx_data <= 25'h0f4f472; state <= S_INIT2; end
			S_INIT2: if (!rx_wr) begin
				rx_wr <= 1'b1; rx_data <= {9'd0, init_cmd(k[2:0])}; k <= k + 4'd1;
				state <= (k == 4'd6) ? S_PAUSE : (k == 4'd7) ? S_PROG : S_INIT; fcnt <= 16'd0; end
			S_PAUSE: if (fcnt >= 16'd8) state <= S_INIT;

			// send single program_no to the edit buffer
			S_PROG: if (!rx_wr) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd2}; flags <= 2'd2; loaded <= program_no; reload <= 1'b0; kind <= 2'd0;
				src <= (x_eb && program_no == loaded) ? SLOTS + 18'd2048 : 18'h10000 + {program_no, 7'd0}; if (program_no != loaded) x_eb <= 1'b0; hdr <= 24'h104000; state <= S_PROG2; end
			// multi: the packet, then the sounds of all parts (todo)
			M_PROG: if (!rx_wr) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd2}; flags <= 2'd2; multi_ld <= multi_no; reload <= 1'b0; kind <= 2'd2; todo <= 16'hffff;
				src <= m_eb ? SLOTS + 18'd2176 : (multi_no[7] ? 18'h3d000 : multi_at) + {multi_no[6:0], 6'd0} + {multi_no[6:0], 4'd0} + {multi_no[6:0], 2'd0} + {multi_no[6:0], 1'd0};
				msame <= 1'b0; medited <= m_eb; hdr <= 24'h116000; state <= S_PROG2; end
			M_PART: if (!exists(part_no)) begin todo[part] <= 1'b0; state <= S_IDLE; end
				else if (!rx_wr) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd2}; flags <= 2'd2; kind <= 2'd1; todo[part] <= 1'b0; pb_v <= 1'b1; pb_p <= part; pb_no <= part_no;
				src <= 18'h10000 + {part_no, 7'd0}; hdr <= {12'h100, part, 8'd0}; state <= S_PROG2; end
			// received sound for a part
			X_PART: if (!rx_full && !rx_wr) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd2}; flags <= 2'd2; kind <= 2'd1;
				src <= SLOTS + {word[3:0], 7'd0}; hdr <= {12'h100, word[3:0], 8'd0}; state <= S_PROG2; end
			// value changed by the buttons, goes on as a received parameter change
			E_SET: begin if (edit_val == 3'd2) p_chan[ep] <= word[3:0]; state <= X_PAR; end
			E_NAME: begin rom_req <= 1'b1; rom_addr <= 18'h10000 + {ed_key[10:0], 7'd0} + idx[6:0]; state <= E_NAMEW; end
			E_NAMEW: if (rom_ack) begin rom_req <= 1'b0; idx <= idx + 16'd1; ed_name <= (idx[6:0] == 7'd83) ? {ed_name[71:0], rom_data[23:16]} : {ed_name[55:0], rom_data}; state <= (idx[6:0] == 7'd83) ? S_IDLE : E_NAME; end
			S_MSAVE: if (msave_copied) state <= S_IDLE;
			// parameter change
			X_PAR: if (!rx_full && !rx_wr) begin state <= X_PAR2; if (flags != 2'd2) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd2}; flags <= 2'd2; end end
			X_PAR2: if (!rx_full && !rx_wr) begin rx_wr <= 1'b1; rx_data <= {1'b0, 22'h3d3d1c, word[22:21]}; state <= X_PAR3; end
			X_PAR3: if (!rx_full && !rx_wr) begin rx_wr <= 1'b1; rx_data <= {2'd0, word[20:14], 1'b0, word[13:7], 1'b0, word[6:0]}; fcnt <= 16'd0; state <= S_IDLE; end
			S_PROG2: if (!rx_wr) begin rx_wr <= 1'b1; rx_data <= 25'h0f47555; state <= S_PROG3; end
			S_PROG3: if (!rx_wr) begin rx_wr <= 1'b1; rx_data <= {1'b0, hdr}; idx <= 16'd0; state <= S_PGET; end
			S_PGET: begin rom_req <= 1'b1; rom_addr <= src + idx[6:0]; state <= S_PGETW; end
			S_PGETW: if (rom_ack) begin rom_req <= 1'b0; word <= rom_data; state <= S_PPUT; end
			S_PPUT: if (!rx_full && sc == 2'd0 && !put_v) begin
				rx_wr <= 1'b1; rx_data <= {1'b0, word}; idx <= idx + 16'd1; fcnt <= 16'd0;
				if (idx[6:0] == 7'd0) begin ld_ver <= word[23:16]; if (kind == 2'd0) program_ver <= word[23:16]; end
				if (kind == 2'd2 && (idx[6:0] == 7'd1 || idx[6:0] == 7'd4)) program_name <= {program_name[63:0], idx[0] ? word[15:0] : word[23:8]};   // bytes 4..13 of a multi
				if (kind == 2'd2 && (idx[6:0] == 7'd2 || idx[6:0] == 7'd3)) program_name <= {program_name[55:0], word};
				if (kind == 2'd0 && idx[6:0] >= 7'd80 && idx[6:0] <= 7'd82) program_name <= {program_name[55:0], word};      // bytes 240..248
				if (kind == 2'd0 && idx[6:0] == 7'd83) program_name <= {program_name[71:0], word[23:16]};                    // byte 249
				state <= (idx == 16'd85) ? S_PWAIT : S_PGET; end
			// the OS converts sounds up to version 5 and sends them back, newer ones are taken without an answer
			S_PWAIT: if (preset_taken || fcnt >= 16'd23438 || (ld_ver >= 8'd6 && fcnt >= 16'd1500)) begin fcnt <= 16'd0; state <= S_IDLE; if (midi_out && kind == 2'd0 && !x_eb) begin send_pend <= 1'b1; ss_pc <= !by_midi; end by_midi <= 1'b0; end

			S_IDLE: begin
				len <= 2'd0;
				if (d_req) begin d_req <= 1'b0; if (n_song != 16'd0) state <= D_START; else program_name <= "No demo   "; end
				else if (multi != multi_act || (multi && (multi_no != multi_ld || reload))) begin idx <= 16'd0; d_on <= 1'b1; state <= D_OFF; end
				else if (!multi && (program_no != loaded || reload)) state <= S_PROG;                   // steps made meanwhile: only the last one is loaded
				else if (sc != 2'd0 || put_v || eb_wr) ;                                     // edit buffer not complete yet
				else if (multi && todo != 16'd0) state <= M_PART;
				else if (save_pend) begin
					save_pend <= 1'b0;
					if (multi) begin if (!mbank_busy) begin msave <= 1'b1; msave_new <= !multi_no[7] || m_eb; msave_slot <= multi_no[6:0]; msame <= 1'b1; state <= S_MSAVE; end end
					else if (!bank_busy) begin save <= 1'b1; save_new <= !in_u || x_eb; save_slot <= program_no[6:0]; save_same <= 1'b1; state <= S_SAVE; end
				end else if (ed_pend) begin ed_pend <= 1'b0; if (ed_on && ed_new != ed_cur) begin word <= {1'b1, 2'd2, 3'd0, ep, ed_par, ed_new}; state <= E_SET; end
				end else if (ed_on && !(ed_nmok && ed_key == {ep, ep_no})) begin ed_key <= {ep, ep_no}; ed_nmok <= 1'b1; idx <= 16'd80; if (exists(ep_no)) state <= E_NAME; else ed_name <= "----------";
				end else if (ev_ok && !ev_pop) begin
					ev_pop <= 1'b1;
					if (ev_sx && ev_q[23]) begin                                               // parameter change
						word <= ev_q[23:0]; state <= X_PAR;
						if (ev_q[22:21] == 2'd0) begin cc_valid <= 1'b1; cc_num <= ev_q[13:7]; cc_val <= ev_q[6:0]; end
						if (ev_q[22]) case (ev_q[13:7])
							7'h7a: begin multi_sel <= (ev_q[6:0] != 7'd0); state <= S_IDLE; end        // play mode
							7'h7c: state <= S_IDLE;                                              // global channel: the channel is mapped here
							7'd105: begin state <= S_IDLE; if (multi && ev_q[20:14] == 7'd0) begin multi_no <= {1'b0, ev_q[6:0]}; m_eb <= 1'b0; if (multi_no == {1'b0, ev_q[6:0]}) reload <= 1'b1; end end
							7'd31, 7'd32, 7'd33: begin state <= S_IDLE; if (multi && ev_q[20:18] == 3'd0) begin   // bank, bank and load, program of a part
								if (ev_q[13:7] == 7'd33) p_prog[ev_q[17:14]] <= ev_q[6:0]; else p_bank[ev_q[17:14]] <= (ev_q[6:4] == 3'd0) ? ev_q[3:0] : 4'd15;
								if (ev_q[13:7] != 7'd31) todo[ev_q[17:14]] <= 1'b1; end end
							7'd34: if (ev_q[20:18] == 3'd0) p_chan[ev_q[17:14]] <= ev_q[3:0];
							default: ;
						endcase
					end else if (ev_sx && ev_q[22]) begin                                      // multi received
						if (ev_q[13:7] == 7'd0) begin multi_sel <= 1'b1; m_eb <= 1'b1; reload <= 1'b1; end
						else if (multi && !m_eb && {1'b0, ev_q[6:0]} == multi_no) reload <= 1'b1;
					end else if (ev_sx) begin                                                  // single received
						ed_nmok <= 1'b0;
						if (ev_q[13:7] == 7'd0 && ev_q[6:0] == 7'h40) begin multi_sel <= 1'b0; x_eb <= 1'b1; reload <= 1'b1; end
						else if (ev_q[13:7] == 7'd0) begin if (multi) begin word <= {17'd0, ev_q[6:0]}; state <= X_PART; end end
						else if (!multi && {4'(ev_q[13:7] - 7'd1), ev_q[6:0]} == program_no) begin x_eb <= 1'b0; reload <= 1'b1; end
					end
					else if (multi && ev_q[23:20] == 4'hc) for (int i = 0; i < 16; i++) begin if (p_chan[i] == ev_q[19:16] && p_fl[i][6]) begin p_prog[i] <= ev_q[14:8]; todo[i] <= 1'b1; end end
					else if (multi && ev_q[23:20] == 4'hb && ev_q[15:8] == 8'd32) for (int i = 0; i < 16; i++) begin if (p_chan[i] == ev_q[19:16]) p_bank[i] <= (ev_q[6:4] == 3'd0) ? ev_q[3:0] : 4'd15; end
					else if (ev_q[23:20] == 4'hc) begin if (exists(pc_no)) begin by_midi <= 1'b1; program_no <= pc_no; x_eb <= 1'b0; state <= S_PROG; end end
					else if (ev_q[23:20] == 4'hb && ev_q[15:8] == 8'd32) begin if (exists({ev_q[3:0], 7'd0}) && ev_q[6:4] == 3'd0) midi_bank <= ev_q[3:0]; end   // takes effect with a program change
					else begin
						word <= ev_q[23:0]; len <= ev_q[25:24]; state <= S_EV;
						if (ev_q[23:20] == 4'hb) begin
							if (!multi && knob_mode != 2'd0 && CC_STORED[ev_q[14:8]]) begin kn_start <= 1'b1; state <= S_KNOB; end
							else begin cc_valid <= 1'b1; cc_num <= ev_q[14:8]; cc_val <= ev_q[6:0]; end
						end
					end
				end else if (fcnt >= 16'd12000) begin word <= 24'hfe0000; len <= 2'd1; state <= S_EV; end
			end
			// one MIDI message, one byte per word
			S_EV: if (!rx_full && !rx_wr) begin
				fcnt <= 16'd0;
				if (flags != 2'd3) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd3}; flags <= 2'd3; end
				state <= S_EVB;
			end
			S_EVB: if (len == 2'd0) state <= d_on ? d_next : S_IDLE;
				else if (!rx_full && !rx_wr) begin rx_wr <= 1'b1; rx_data <= {1'b0, word[23:16], 16'd0}; word <= {word[15:0], 8'd0}; len <= len - 2'd1; end
			S_KNOB: if (kn_done) begin
				cc_valid <= 1'b1; cc_num <= word[14:8]; cc_val <= kn_new; word[6:0] <= kn_new;
				state <= (kn_new == eb_q[6:0]) ? S_IDLE : S_EV; end                          // nothing to send if unchanged
			S_SAVE: if (save_copied) state <= S_IDLE;                                    // the edit buffer must not change here
			// demo song
			D_START: begin
				demo <= 1'b1; d_on <= 1'b1; d_stop <= 1'b0; d_addr <= song_at; d_left <= n_song; d_have <= 2'd0; d_per <= 16'd4630; d_ahead <= 11'sd9;
				program_name <= "Demo Song "; state <= D_WAIT; end
			D_BYTE: if (d_have != 2'd0) begin d_byte <= d_word[23:16]; d_word <= {d_word[15:0], 8'd0}; d_have <= d_have - 2'd1; d_left <= d_left - 16'd1; state <= d_ret; end
				else begin rom_req <= 1'b1; rom_addr <= d_addr; state <= D_BYTEW; end
			D_BYTEW: if (rom_ack) begin rom_req <= 1'b0; d_word <= rom_data; d_have <= 2'd3; d_addr <= d_addr + 18'd1; state <= D_BYTE; end
			D_NEXT: if (d_left == 16'd0) begin idx <= 16'd0; state <= D_OFF; end else begin d_ret <= D_STAT; state <= D_BYTE; end
			D_STAT: begin
				word <= {d_byte, 16'd0}; d_n <= 2'd1; d_ret <= D_MSG; state <= D_BYTE;
				d_len <= (d_byte[7:5] == 3'b110) ? 2'd2 : 2'd3;
				if (d_byte == 8'hf0) begin d_ret <= D_RAW; state <= (flags != 2'd2) ? D_RAWF : D_BYTE; end
				else if (d_byte == 8'hfe) begin len <= 2'd1; d_next <= D_DELAY; state <= S_EV; end
				else if (d_byte == 8'hfc || !d_byte[7]) begin idx <= 16'd0; state <= D_OFF; end        // end of the song
			end
			// packet for the DSP as it is, three bytes per word
			D_RAWF: if (!rx_full && !rx_wr) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd2}; flags <= 2'd2; state <= D_BYTE; end
			D_RAW: if (d_n == 2'd3) begin
					if (!rx_full && !rx_wr) begin rx_wr <= 1'b1; rx_data <= {1'b0, word}; word <= 24'd0; d_n <= 2'd0; fcnt <= 16'd0; state <= (d_len == 2'd0) ? D_DELAY : D_BYTE; end
				end else begin
					case (d_n) 2'd0: word[23:16] <= d_byte; 2'd1: word[15:8] <= d_byte; default: word[7:0] <= d_byte; endcase
					if (d_byte == 8'hf7) begin d_len <= 2'd0; d_n <= 2'd3; end
					else begin d_n <= d_n + 2'd1; if (d_n != 2'd2) state <= D_BYTE; end
				end
			D_MSG: begin
				if (d_n == 2'd1) word[15:8] <= d_byte; else word[7:0] <= d_byte;
				d_n <= d_n + 2'd1; state <= D_BYTE;
				if (d_n + 2'd1 == d_len) begin
					len <= d_len; d_next <= D_DELAY; state <= S_EV;
					if (word[23:16] == 8'hf1) begin d_per <= 16'd0 - {d_byte, word[15:8]}; state <= D_DELAY; end
				end
			end
			D_DELAY: begin d_ret <= D_ADD; state <= D_BYTE; end
			D_ADD: state <= D_WAIT;                                                      // the delay is added below
			D_WAIT: if (d_stop || reload || multi != multi_act || (multi ? multi_no != multi_ld : program_no != loaded)) begin idx <= 16'd0; state <= D_OFF; end
				else if (d_ahead <= 11'sd0) state <= D_NEXT;
				else if (fcnt >= 16'd12000) begin word <= 24'hfe0000; len <= 2'd1; d_next <= D_WAIT; state <= S_EV; end
			// all notes off on all channels, a moment to fade out, single or multi mode and the selected sound or multi
			D_OFF: if (idx == 16'd16) state <= D_TAIL;
				else begin word <= {4'hb, idx[3:0], 8'd123, 8'd0}; len <= 2'd3; idx <= idx + 16'd1; d_next <= D_OFF; state <= S_EV; end
			D_TAIL: if (fcnt >= 16'd4000) state <= D_MODE;
			D_MODE: if (!rx_full && !rx_wr) begin rx_wr <= 1'b1; rx_data <= {23'h400000, 2'd2}; flags <= 2'd2; state <= D_MODE2; end
			D_MODE2: if (!rx_wr) begin rx_wr <= 1'b1; rx_data <= 25'h0f4f472; state <= D_MODE3; end
			D_MODE3: if (!rx_wr) begin rx_wr <= 1'b1; rx_data <= {9'd0, 8'h7a, 6'd0, multi, 1'b0}; demo <= 1'b0; d_on <= 1'b0; multi_act <= multi; state <= multi ? M_PROG : S_PROG; end
			default: ;   // S_BAD
		endcase

		// time base of the demo song; d_ahead: ticks until the next event
		if (state == D_START) begin d_pre <= 7'd0; d_us <= 16'd4630; end
		else if (d_pre != 7'd0) d_pre <= d_pre - 7'd1;
		else begin d_pre <= 7'(CLK_HZ / 1_000_000 - 1); d_us <= d_tick ? d_per - 16'd1 : d_us - 16'd1; end
		if (state != D_START && (d_tick || state == D_ADD)) d_ahead <= d_ahead + ((state == D_ADD) ? 11'(d_byte) : 11'sd0) - ((d_tick && d_ahead > -11'sd500) ? 11'sd1 : 11'sd0);

		put_v <= 1'b0; ss_send <= 1'b0;
		if (eb_wr && kind == 2'd2 && !sw_tx) case (eb_addr[7:4])                         // settings of the parts from the multi as it is sent
			4'd2: p_bank[eb_addr[3:0]] <= (eb_data < 8'd16) ? eb_data[3:0] : 4'd15;
			4'd3: p_prog[eb_addr[3:0]] <= eb_data[6:0];
			4'd4: p_chan[eb_addr[3:0]] <= eb_data[3:0];
			4'd15: p_fl[eb_addr[3:0]] <= eb_data;                                    // program change enabled
			default: ;
		endcase
		if ((rq_hit || send_req) && running) begin send_pend <= 1'b1; ss_pc <= 1'b0; end
		if (send_pend && state == S_IDLE && sc == 2'd0 && !put_v && !eb_wr && program_no == loaded) begin ss_send <= 1'b1; send_pend <= 1'b0; end
		if (state == S_PPUT && !rx_full && sc == 2'd0 && !put_v) begin put_v <= 1'b1; put_i <= idx[6:0]; end
		if (save_req && running) save_pend <= 1'b1;
		if (multi) begin send_pend <= 1'b0; end
		if (demo_req && running) begin if (demo) d_stop <= 1'b1; else d_req <= 1'b1; end
		if (demo) begin                                                                  // MIDI input is dropped, a program change ends the song
			save_pend <= 1'b0; send_pend <= 1'b0; d_req <= 1'b0;
			ev_pop <= ev_ok && !ev_pop;
			if (ev_ok && !ev_pop && !ev_sx) begin
				if (!multi && ev_q[23:20] == 4'hc && exists(pc_no)) begin program_no <= pc_no; by_midi <= 1'b1; d_stop <= 1'b1; end
				if (!multi && ev_q[23:20] == 4'hb && ev_q[15:8] == 8'd32 && exists({ev_q[3:0], 7'd0}) && ev_q[6:4] == 3'd0) midi_bank <= ev_q[3:0];
			end
		end
		if (msave_done) begin
			if (msave_result == 3'd0 && msame && multi_no == multi_ld && !reload) begin
				m_eb <= 1'b0; multi_no <= {1'b1, msaved_slot}; multi_ld <= {1'b1, msaved_slot};
				if (msave_done_new) program_name[23:0] <= {8'h20, msave_digits};
			end
			msame <= 1'b0;
			if (msave_result != 3'd0 && msame) medited <= 1'b1;
		end
		if (msave_copied) medited <= 1'b0;
		if (mp_v) begin medited <= 1'b1; if (fl_v) p_fl[wprt] <= fl_new; end
		if (save_done) begin
			if (save_result == 3'd0 && save_same && program_no == loaded && !reload) begin       // still the same sound: it is now the saved one
				x_eb <= 1'b0; program_no <= 11'd1280 + saved_slot; loaded <= 11'd1280 + saved_slot; midi_bank <= 4'd10;
				if (midi_out && save_done_new) begin send_pend <= 1'b1; ss_pc <= 1'b1; end
				if (save_done_new) program_name[23:0] <= {8'h20, save_digits};
			end
			save_same <= 1'b0;
			if (save_result != 3'd0 && save_same) edited <= 1'b1;
		end
		if (save_copied) edited <= 1'b0;                                                 // later changes count again
		if (px_v || cc_v || (kn_wr && kn_new != eb_q[6:0])) edited <= 1'b1;
		if (state == S_PROG) edited <= x_eb && program_no == loaded;
		if (state == S_PROG || state == M_PROG) save_same <= 1'b0;
		if (stp_v || bnk_v || user_loaded) by_midi <= 1'b0;
		if (ed_on) begin
			if (stp_v && edit_val != 3'd0) begin ed_pend <= 1'b1; ed_step <= stp; end
			if ((stp_v || bnk_v) && edit_val == 3'd0) begin {p_bank[ep], p_prog[ep]} <= nxt[10:0]; todo[ep] <= 1'b1; medited <= 1'b1; end
		end else if (multi) begin if (stp_v) begin multi_no <= mnxt; m_eb <= 1'b0; end end
		else if (stp_v || bnk_v) begin program_no <= nxt[10:0]; midi_bank <= nxt[10:7]; end
		if (user_loaded) begin program_no <= 11'd256; midi_bank <= 4'd2; reload <= 1'b1; x_eb <= 1'b0; end
		mode_q <= multi_mode; if (mode_q != multi_mode) multi_sel <= multi_mode;

		if (rst) begin
			state <= S_HDR; k <= 4'd0; d_on <= 1'b0; multi_act <= 1'b0; multi_sel <= multi_mode; x_eb <= 1'b0; m_eb <= 1'b0; multi_no <= 8'd0; multi_ld <= 8'd0; medited <= 1'b0; ed_pend <= 1'b0; ed_nmok <= 1'b0; msame <= 1'b0; msave <= 1'b0; todo <= 16'd0; have_multi <= 1'b0; kind <= 2'd0; dsp_rst <= 1'b1; demo <= 1'b0; d_stop <= 1'b0; d_req <= 1'b0; n_song <= 16'd0; rom_req <= 1'b0; rx_wr <= 1'b0; program_no <= 11'd0; loaded <= 11'd0; midi_bank <= 4'd0; reload <= 1'b0; flags <= 2'd0; save <= 1'b0; edited <= 1'b0; by_midi <= 1'b0; send_pend <= 1'b0; ss_send <= 1'b0; ss_pc <= 1'b0; save_pend <= 1'b0; save_same <= 1'b0; put_v <= 1'b0; fcnt <= 16'd0;
		end
	end
endmodule
