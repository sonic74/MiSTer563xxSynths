// Microwave II: CPU32 with RAM, ROM (outside, 16 bit words), the 68331 peripherals, the front panel controller and the DSP.
// 68331 address map as gearmulator's XtUc (addresses masked to 21 bits): RAM $0-$1ffff, ROM $100000-$13ffff, peripherals at
// (address & $fffff): HI08 $fe000, GPT $ff900, SIM $ffa00, QSM $ffc00. Long accesses are two word accesses, high word first.
module mw_core #(
	parameter int CLK_HZ = 72_000_000
)(
	input  logic        clk,
	input  logic        rst,

	// ROM (firmware image), word reads, held until ack
	output logic        rom_req,
	output logic [17:1] rom_addr,
	input  logic        rom_ack,
	input  logic [31:0] rom_data,         // the word and, if rom_two, the one behind it
	input  logic        rom_two,
	output logic        rom_prog,
	// instruction buffer of mw_rom: answers in the same clock
	output logic [17:1] rom_faddr,
	input  logic        rom_hit, rom_hit2,
	input  logic [31:0] rom_fdata,
	output logic        rom_take, rom_take2,
	// writes into the flash, held until ack (mw_flash)
	output logic        flw_req, flw_word,
	output logic [15:0] flw_data,
	input  logic        flw_ack,

	// MIDI
	input  logic        midi_rx_valid,
	input  logic [7:0]  midi_rx_data,
	output logic        midi_tx_valid,
	output logic [7:0]  midi_tx_data,

	// front panel
	input  logic [9:0]  buttons,
	input  logic [7:0]  enc [8],
	output logic [7:0]  enc_taken,
	input  logic [6:0]  lcd_ra,
	output logic [7:0]  lcd_rd,
	output logic [31:0] leds,
	output logic        lcd_changed,
	output logic [55:0] lcd_loc,
	output logic [39:0] lcd_title,
	output logic [31:0] lcd_demo,

	// audio: ESSI0 frame {slot1 TX1, slot1 TX0, slot0 TX1, slot0 TX0}
	output logic [95:0] audio4,
	output logic        audio_strobe,

	// for the picture of the wavetables (mw_table_view)
	output logic        wv_we, output logic [16:0] wv_a, output logic [7:0] wv_d,
	output logic        rs_we, output logic [4:0]  rs_k, output logic [8:0] rs_w,
	output logic        lv_we, output logic [3:0]  lv_n, output logic       lv_on,

	// DDR3 for the effects memory (mw_fx_mem)
	input  logic        fx_busy,
	output logic        fx_rd, fx_we,
	output logic [16:1] fx_addr,
	output logic [63:0] fx_din,
	output logic [7:0]  fx_be,
	input  logic [63:0] fx_dout,
	input  logic        fx_valid,

	// debug
	output logic        dbg_insn,
	output logic [31:0] dbg_pc,
	output logic        dbg_bad,
	output logic        dbg_dsp_unimpl
);
	//==============================================================================================
	// CPU
	//==============================================================================================
	logic        bus_req, bus_we, bus_prog, bus_ack, irq_ack;
	logic [1:0]  bus_sz;
	logic [31:0] bus_addr, bus_wdata, bus_rdata;
	logic [2:0]  irq_level, irq_ack_level;
	logic [7:0]  irq_vector;
	cpu32 cpu (
		.clk, .rst, .ce(1'b1), .reset_pc(32'h00100100), .reset_sp(32'd0),
		.bus_req, .bus_we, .bus_prog, .bus_sz, .bus_addr, .bus_wdata, .bus_rdata, .bus_ack,
		.irq_level, .irq_vector, .irq_ack, .irq_ack_level,
		.reset_out(), .stopped(), .dbg_hold(1'b0), .dbg_insn, .dbg_pc, .dbg_bad
	);

	//==============================================================================================
	// bus: an access is split into byte or word cycles
	//==============================================================================================
	logic [1:0]  part;                     // word of a long
	logic        wait_ram;
	logic [31:0] acc;                      // read data collected
	logic [2:0]  nparts;
	logic [20:0] ca;                       // address of the current cycle
	logic        cword;                    // current cycle is a word
	logic [15:0] cwd;                      // write data of the current cycle

	// cycle list: long = word at a, word at a+2; word at an odd address = two bytes; byte
	wire [20:0] a0 = bus_addr[20:0];
	always_comb begin
		nparts = bus_sz == 2'd2 ? (a0[0] ? 3'd4 : 3'd2) : bus_sz == 2'd1 ? (a0[0] ? 3'd2 : 3'd1) : 3'd1;
		cword = !a0[0] && bus_sz != 2'd0;
		ca = a0 + (cword ? {18'd0, part, 1'b0} : {19'd0, part});
		case (bus_sz)
			2'd2: cwd = a0[0] ? {8'd0, 8'(bus_wdata >> (5'd24 - {part, 3'd0}))} : (part == 2'd0 ? bus_wdata[31:16] : bus_wdata[15:0]);
			2'd1: cwd = a0[0] ? {8'd0, part == 2'd0 ? bus_wdata[15:8] : bus_wdata[7:0]} : bus_wdata[15:0];
			default: cwd = {8'd0, bus_wdata[7:0]};
		endcase
	end
	wire is_ram = ca < 21'h020000;
	wire is_rom = ca >= 21'h100000 && ca < 21'h140000;
	wire [19:0] pa = ca[19:0];
	wire is_hdi = pa[19:3] == 17'h1fc00;   // fe000-fe007
	wire is_per = !is_ram && !is_rom && (pa[19:6] == 14'h3fe4 || pa[19:7] == 13'h1ff4 || pa[19:9] == 11'h7fe);

	// RAM: the firmware uses $0-$ffff and, at boot, a few bytes of code at $10000 (it reprograms the chip selects from there).
	// 64 KB in two byte wide halves, $10000-$1ffff is a 256 byte block (repeating).
	logic [7:0] rh_q, rl_q, xh_q, xl_q;
	logic       hi_q;
	wire act = bus_req && !bus_ack;           // a CPU access is being done
	wire ram_we = act && is_ram && bus_we && !wait_ram;
	wire wh = ram_we && (cword || !ca[0]);
	wire wl = ram_we && (cword || ca[0]);
	ram_sdp #(.AW(15), .DW(8)) ramh (.clk, .we(wh && !ca[16]), .wa(ca[15:1]), .wd(cword ? cwd[15:8] : cwd[7:0]), .re(1'b1), .ra(ca[15:1]), .q(rh_q));
	ram_sdp #(.AW(15), .DW(8)) raml (.clk, .we(wl && !ca[16]), .wa(ca[15:1]), .wd(cwd[7:0]), .re(1'b1), .ra(ca[15:1]), .q(rl_q));
	logic [7:0] xh [128], xl [128];
	always_ff @(posedge clk) begin
		if (wh && ca[16]) xh[ca[7:1]] <= cword ? cwd[15:8] : cwd[7:0];
		if (wl && ca[16]) xl[ca[7:1]] <= cwd[7:0];
		xh_q <= xh[ca[7:1]]; xl_q <= xl[ca[7:1]]; hi_q <= ca[16];
	end

	// peripherals
	logic [15:0] per_rd, hdi_rd;
	wire per_req = act && is_per;
	wire hdi_req = act && is_hdi && !is_ram && !is_rom;

	// read data of this cycle (combinational for peripherals, after one cycle for RAM, with rom_ack for ROM)
	logic [15:0] cyc_rd;
	logic        cyc_done;
	always_comb begin
		cyc_rd = 16'd0; cyc_done = 1'b0;
		if (is_ram) begin cyc_done = wait_ram || bus_we; cyc_rd = hi_q ? (cword ? {xh_q, xl_q} : {8'd0, ca[0] ? xl_q : xh_q}) : (cword ? {rh_q, rl_q} : {8'd0, ca[0] ? rl_q : rh_q}); end
		else if (is_rom) begin cyc_done = bus_we ? flw_ack : rom_ack; cyc_rd = cword ? rom_data[31:16] : {8'd0, ca[0] ? rom_data[23:16] : rom_data[31:24]}; end
		else if (is_hdi) begin cyc_done = 1'b1; cyc_rd = hdi_rd; end
		else if (is_per) begin cyc_done = 1'b1; cyc_rd = per_rd; end
		else cyc_done = 1'b1;                                             // unmapped: 0, HI08 B/C included
	end
	// words and longs in the instruction buffer: the whole access in one clock
	wire is_long = bus_sz == 2'd2;
	wire fast = act && bus_addr[20:18] == 3'b100 && !bus_we && !a0[0] && bus_sz != 2'd0 && part == 2'd0 && (is_long ? rom_hit2 : rom_hit);
	assign rom_faddr = bus_addr[17:1];
	assign rom_take = fast;
	assign rom_take2 = is_long;
	assign rom_prog = bus_prog;
	assign flw_req = act && is_rom && bus_we;
	assign flw_word = cword;
	assign flw_data = cwd;
	assign rom_req = act && is_rom && !bus_we && !fast;
	assign rom_addr = ca[17:1];

	always_ff @(posedge clk) begin
		if (!bus_req) bus_ack <= 1'b0;          // the acknowledge stays until the CPU (with its clock enable) takes the request away
		if (rst) begin part <= 2'd0; wait_ram <= 1'b0; acc <= 32'd0; bus_ack <= 1'b0; end
		else if (act) begin
			if (fast) begin
				bus_ack <= 1'b1; bus_rdata <= is_long ? rom_fdata : {16'd0, rom_fdata[31:16]};
			end else if (is_rom && rom_ack && rom_two && is_long && cword && part == 2'd0) begin
				bus_ack <= 1'b1; bus_rdata <= rom_data;                                // a long within one line
			end else if (is_ram && !bus_we && !wait_ram) wait_ram <= 1'b1;                   // RAM read data next cycle
			else if (cyc_done) begin
				logic [31:0] na;
				wait_ram <= 1'b0;
				na = cword ? {acc[15:0], cyc_rd} : {acc[23:0], cyc_rd[7:0]};
				acc <= na;
				if ({1'b0, part} + 3'd1 == nparts) begin
					part <= 2'd0; acc <= 32'd0; bus_ack <= 1'b1;
					bus_rdata <= bus_sz == 2'd2 ? na : bus_sz == 2'd1 ? {16'd0, na[15:0]} : {24'd0, na[7:0]};
				end else part <= part + 2'd1;
			end
		end
	end

	//==============================================================================================
	// peripherals, HI08, front panel, DSP
	//==============================================================================================
	logic        spi_tx, spi_rx_we, dsp_reset, sci_tx_valid;
	logic [3:0]  spi_idx, spi_rx_idx;
	logic [15:0] spi_data, spi_rx_data;
	mw_uc_periph #(.CLK_HZ(CLK_HZ)) per (
		.clk, .rst, .p_req(per_req), .p_we(bus_we), .p_word(cword), .p_addr(pa), .p_wdata(cwd), .p_rdata(per_rd),
		.irq_level, .irq_vector,
		.sci_rx_valid(midi_rx_valid), .sci_rx_data(midi_rx_data), .sci_tx_valid(midi_tx_valid), .sci_tx_data(midi_tx_data),
		.spi_tx, .spi_idx, .spi_data, .spi_rx_we, .spi_rx_idx, .spi_rx_data, .dsp_reset
	);
	mw_pic pic (.clk, .rst, .spi_tx, .spi_idx, .spi_data, .spi_rx_we, .spi_rx_idx, .spi_rx_data,
		.buttons, .enc, .enc_taken, .lcd_ra, .lcd_rd, .leds, .lcd_changed, .lcd_loc, .lcd_title, .lcd_demo);

	logic        dsp_rst, dsp_h_we, host_rx_wr, host_rx_full, host_tx_rd, host_tx_empty;
	logic [23:0] dsp_pc, dsp_h_addr, dsp_h_wdata, host_tx_data;
	logic [25:0] host_rx_data;
	logic [1:0]  host_flags_out;
	mw_hdi hdi (
		.clk, .rst, .p_req(hdi_req), .p_we(bus_we), .p_word(cword), .p_addr(pa[2:0]), .p_wdata(cwd), .p_rdata(hdi_rd),
		.dsp_reset, .dsp_rst, .dsp_pc, .dsp_h_we, .dsp_h_addr, .dsp_h_wdata,
		.host_rx_wr, .host_rx_data, .host_rx_full, .host_tx_rd, .host_tx_data, .host_tx_empty, .host_flags_out
	);
	mw_dsp #(.CLK_HZ(CLK_HZ)) dsp (
		.clk, .rst(rst || dsp_rst), .reset_pc(dsp_pc),
		.h_we(dsp_h_we), .h_space(2'd0), .h_addr(dsp_h_addr), .h_wdata(dsp_h_wdata),
		.host_rx_wr, .host_rx_data, .host_rx_full, .host_rx_count(), .host_tx_rd, .host_tx_data, .host_tx_empty, .host_flags_out,
		.audio4, .audio_strobe, .wv_we, .wv_a, .wv_d, .rs_we, .rs_k, .rs_w, .lv_we, .lv_n, .lv_on,
		.fx_busy, .fx_rd, .fx_we, .fx_addr, .fx_din, .fx_be, .fx_dout, .fx_valid,
		.dbg_hold(1'b0), .dbg_retire(), .dbg_retire_pc(), .dbg_retire_int(), .dbg_retire_ir(), .dbg_unimpl(dbg_dsp_unimpl),
		.dbg_x1_tag(), .dbg_x1_pc(), .dbg_in_long(), .dbg_dsr0_ovr(1'b0), .dbg_dsr0_val(24'd0)
	);
endmodule
