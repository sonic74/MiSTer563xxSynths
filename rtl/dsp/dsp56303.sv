// DSP56303 (Virus A configuration): core + peripherals + memory
module dsp56303 #(
	parameter int CLK_HZ = 96_000_000,
	parameter bit EMU_COMPAT = 1'b1
)(
	input  logic        clk,
	input  logic        rst,            // hold in reset while loading the boot code
	input  logic [23:0] reset_pc,

	// host load port (only while rst)
	input  logic        h_we,
	input  logic [1:0]  h_space,
	input  logic [23:0] h_addr,
	input  logic [23:0] h_wdata,

	// HI08 host side
	input  logic        host_rx_wr,
	input  logic [24:0] host_rx_data,
	output logic        host_rx_full,
	output logic [9:0]  host_rx_count,
	input  logic        host_tx_rd,
	output logic [23:0] host_tx_data,
	output logic        host_tx_empty,
	output logic [1:0]  host_flags_out,

	// audio
	output logic [23:0] audio_l,
	output logic [23:0] audio_r,
	output logic        audio_strobe,

	// listening, see dsp_mem
	output logic        t_sx, t_sy, t_rd,
	output logic [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra,

	// debug
	output logic        dbg_retire,
	output logic [23:0] dbg_retire_pc,
	output logic        dbg_unimpl,
	output logic        dbg_ce
);

	logic        f_req;  logic [23:0] f_addr, f_data;
	logic        m_rdx, m_rdy, m_rdp, m_ready, m_selx, m_selp, s_x, s_y, s_p, s_ready;
	logic [23:0] m_xa, m_ya, m_pa, x_q, y_q, p_q, s_xa, s_ya, s_pa, s_xd, s_yd, s_pd;
	logic        s_xext, s_yext, s_pext;
	logic        io_rd, io_wr, io_space, io_rspace;
	logic [6:0]  io_addr, io_raddr;
	logic [23:0] io_wdata, io_rdata;
	logic        irq_pending, irq_ack;
	logic [1:0]  irq_level;
	logic [7:0]  irq_vector, irq_ack_vector;
	wire         ce = 1'b1;
	assign dbg_ce = 1'b1;

	dsp56k_core #(.EMU_COMPAT(EMU_COMPAT)) core (
		.clk, .rst, .reset_pc, .f_req, .f_addr, .f_data,
		.m_rdx, .m_rdy, .m_rdp, .m_selx, .m_selp, .m_xa, .m_ya, .m_pa, .m_ready, .x_q, .y_q, .p_q,
		.s_x, .s_y, .s_p, .s_xa, .s_ya, .s_pa, .s_xd, .s_yd, .s_pd, .s_xext, .s_yext, .s_pext, .s_ready,
		.io_rspace, .io_raddr, .io_rdata, .io_rd, .io_wr, .io_space, .io_addr, .io_wdata,
		.irq_pending, .irq_level, .irq_vector, .irq_ack, .irq_ack_vector,
		.dbg_hold(1'b0), .dbg_retire, .dbg_retire_pc, .dbg_retire_int(), .dbg_retire_ir(), .dbg_unimpl,
		.dbg_x1_io(), .dbg_x1_tag(), .dbg_x2_exec(), .dbg_x1_pc(), .dbg_in_long()
	);
	dsp_mem mem (.*);

	// slot clock: 2 slots per frame at 12 MHz / 256 = 46875 Hz frames
	// timer clock: DSP clock / 2 = 36 MHz (72 MHz chip clock)
	localparam int SLOT_HZ = 93750;
	logic [31:0] slot_acc, tim_acc;
	logic slot_tick, timer_tick;
	always_ff @(posedge clk) begin
		if (rst) begin
			slot_acc <= 0; tim_acc <= 0; slot_tick <= 0; timer_tick <= 0;
		end else begin
			// fractional accumulators (ticks are held until consumed with ce)
			if (slot_tick && ce) slot_tick <= 1'b0;
			if (timer_tick && ce) timer_tick <= 1'b0;
			if (slot_acc + SLOT_HZ >= CLK_HZ) begin slot_acc <= slot_acc + SLOT_HZ - CLK_HZ; slot_tick <= 1'b1; end
			else slot_acc <= slot_acc + SLOT_HZ;
			if (tim_acc + 36_000_000 >= CLK_HZ) begin tim_acc <= tim_acc + 36_000_000 - CLK_HZ; timer_tick <= 1'b1; end
			else tim_acc <= tim_acc + 36_000_000;
		end
	end

	dsp56303_periph #(.HOST_FIFO_AW(9)) periph (
		.clk, .rst, .ce,
		.io_rspace, .io_raddr, .io_rd, .io_wr, .io_space, .io_addr, .io_wdata, .io_rdata,
		.irq_pending, .irq_level, .irq_vector, .irq_ack, .irq_ack_vector,
		.slot_tick(slot_tick), .slot_restart(), .timer_tick(timer_tick),
		.audio_l, .audio_r, .audio_strobe, .audio_in_l(24'd0), .audio_in_r(24'd0), .audio4(),
		.dma_rd(), .dma_wr(), .dma_space(), .dma_addr(), .dma_wdata(), .dma_ack(1'b0), .dma_rdata(24'd0),
		.host_rx_wr, .host_rx_data, .host_rx_full, .host_rx_count, .host_tx_rd, .host_tx_data, .host_tx_empty,
		.host_flags_out, .dbg_iprp(), .dbg_iprc(), .dbg_dsr0_ovr(1'b0), .dbg_dsr0_val(24'd0)
	);

endmodule
