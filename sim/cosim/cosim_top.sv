// core + real memory system, peripherals and interrupts driven by the test bench
module cosim_top (
	input logic clk, rst, input logic [23:0] reset_pc,
	input logic h_we, input logic [1:0] h_space, input logic [23:0] h_addr, h_wdata,
	output logic io_rspace, output logic [6:0] io_raddr, input logic [23:0] io_rdata,
	output logic io_rd, io_wr, io_space, output logic [6:0] io_addr, output logic [23:0] io_wdata,
	input logic irq_pending, input logic [1:0] irq_level, input logic [7:0] irq_vector,
	output logic irq_ack, output logic [7:0] irq_ack_vector,
	input logic dbg_hold, output logic dbg_retire, output logic [23:0] dbg_retire_pc, output logic dbg_retire_int,
	output logic [23:0] dbg_retire_ir, output logic dbg_unimpl,
	output logic dbg_x1_io, dbg_x1_tag, dbg_x2_exec, output logic [23:0] dbg_x1_pc
);
	logic f_req, m_rdx, m_rdy, m_rdp, m_ready, m_selx, m_selp, s_x, s_y, s_p, s_ready;
	logic [23:0] f_addr, f_data, m_xa, m_ya, m_pa, x_q, y_q, p_q, s_xa, s_ya, s_pa, s_xd, s_yd, s_pd;
	logic s_xext, s_yext, s_pext;
	logic dbg_in_long;
	dsp56k_core core (.*);
	logic t_sx, t_sy, t_rd; logic [23:0] t_xa, t_xd, t_ya, t_yd, t_xq, t_ra;
	dsp_mem mem (.*);
endmodule
