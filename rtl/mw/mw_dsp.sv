// DSP56303 in the configuration of the Microwave II: core, peripherals with DMA and host commands, memory (mw_dsp_mem).
// ESSI0 slot clock: 2 slots per 40 kHz frame, from the DSP clock (CLK_HZ / 80000 clocks per slot).
module mw_dsp #(
	parameter int CLK_HZ = 72_000_000
)(
	input  logic        clk,
	input  logic        rst,            // hold in reset while loading the boot code
	input  logic [23:0] reset_pc,

	// load port (only while rst)
	input  logic        h_we,
	input  logic [1:0]  h_space,
	input  logic [23:0] h_addr,
	input  logic [23:0] h_wdata,

	// HI08 host side: bit 24 = host flags entry, bit 25 = host command (vector in 7:0)
	input  logic        host_rx_wr,
	input  logic [25:0] host_rx_data,
	output logic        host_rx_full,
	output logic [9:0]  host_rx_count,
	input  logic        host_tx_rd,
	output logic [23:0] host_tx_data,
	output logic        host_tx_empty,
	output logic [1:0]  host_flags_out,

	// audio: the four words of an ESSI0 frame {slot1 TX1, slot1 TX0, slot0 TX1, slot0 TX0}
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

	// debug / test bench
	input  logic        dbg_hold,
	output logic        dbg_retire,
	output logic [23:0] dbg_retire_pc,
	output logic        dbg_retire_int,
	output logic [23:0] dbg_retire_ir,
	output logic        dbg_unimpl,
	output logic        dbg_x1_tag,
	output logic [23:0] dbg_x1_pc,
	output logic        dbg_in_long,
	input  logic        dbg_dsr0_ovr,       // test bench: value of DMA DSR0 reads
	input  logic [23:0] dbg_dsr0_val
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
	logic        dma_rd, dma_wr, dma_space, dma_ack;
	logic [23:0] dma_addr, dma_wdata, dma_rdata;

	dsp56k_core #(.EMU_COMPAT(1'b1), .MW_MAP(1'b1)) core (
		.clk, .rst, .reset_pc, .f_req, .f_addr, .f_data,
		.m_rdx, .m_rdy, .m_rdp, .m_selx, .m_selp, .m_xa, .m_ya, .m_pa, .m_ready, .x_q, .y_q, .p_q,
		.s_x, .s_y, .s_p, .s_xa, .s_ya, .s_pa, .s_xd, .s_yd, .s_pd, .s_xext, .s_yext, .s_pext, .s_ready,
		.io_rspace, .io_raddr, .io_rdata, .io_rd, .io_wr, .io_space, .io_addr, .io_wdata,
		.irq_pending, .irq_level, .irq_vector, .irq_ack, .irq_ack_vector,
		.dbg_hold, .dbg_retire, .dbg_retire_pc, .dbg_retire_int, .dbg_retire_ir, .dbg_unimpl,
		.dbg_x1_io(), .dbg_x1_tag, .dbg_x2_exec(), .dbg_x1_pc, .dbg_in_long
	);
	mw_dsp_mem mem (.*);

	localparam int SLOT_CLKS = CLK_HZ / 80000;
	logic [15:0] slot_cnt;
	logic slot_tick, slot_restart, timer_tick;
	always_ff @(posedge clk) begin
		slot_tick <= 1'b0;
		timer_tick <= !timer_tick && !rst;     // DSP clock / 2
		if (rst || slot_restart) slot_cnt <= 16'd0;
		else if (slot_cnt == 16'(SLOT_CLKS - 1)) begin slot_cnt <= 16'd0; slot_tick <= 1'b1; end
		else slot_cnt <= slot_cnt + 16'd1;
	end

	dsp56303_periph #(.HOST_FIFO_AW(9), .MW(1'b1)) periph (
		.clk, .rst, .ce(1'b1),
		.io_rspace, .io_raddr, .io_rd, .io_wr, .io_space, .io_addr, .io_wdata, .io_rdata,
		.irq_pending, .irq_level, .irq_vector, .irq_ack, .irq_ack_vector,
		.slot_tick, .slot_restart, .timer_tick,
		.audio_l(), .audio_r(), .audio_strobe, .audio_in_l(24'd0), .audio_in_r(24'd0), .audio4,
		.dma_rd, .dma_wr, .dma_space, .dma_addr, .dma_wdata, .dma_ack, .dma_rdata,
		.host_rx_wr, .host_rx_data, .host_rx_full, .host_rx_count, .host_tx_rd, .host_tx_data, .host_tx_empty,
		.host_flags_out, .dbg_iprp(), .dbg_iprc(), .dbg_dsr0_ovr, .dbg_dsr0_val
	);
endmodule
