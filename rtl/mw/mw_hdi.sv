// HI08 as the 68331 sees it ($fe000-$fe007, gearmulator's Hdi08): ICR, CVR, ISR, IVR, transmit/receive bytes H M L at 5 6 7.
// Words to the DSP go into its host FIFO, host flags and host commands as in-band entries behind the words before them.
// While the DSP is not booted, the words are its bootstrap: length, address, then the program, which is written into P memory.
module mw_hdi (
	input  logic        clk,
	input  logic        rst,

	input  logic        p_req,
	input  logic        p_we,
	input  logic        p_word,
	input  logic [2:0]  p_addr,
	input  logic [15:0] p_wdata,
	output logic [15:0] p_rdata,

	// DSP
	input  logic        dsp_reset,            // from port QS: start the bootstrap again
	output logic        dsp_rst,
	output logic [23:0] dsp_pc,
	output logic        dsp_h_we,
	output logic [23:0] dsp_h_addr,
	output logic [23:0] dsp_h_wdata,
	output logic        host_rx_wr,
	output logic [25:0] host_rx_data,
	input  logic        host_rx_full,
	output logic        host_tx_rd,
	input  logic [23:0] host_tx_data,
	input  logic        host_tx_empty,
	input  logic [1:0]  host_flags_out        // HF2, HF3
);
	logic [7:0]  icr, cvr, ivr;
	logic [7:0]  txh, txm, txl;
	logic        rxdf;
	logic [23:0] rxd;
	logic [1:0]  hf_sent;
	// bootstrap
	logic [1:0]  bst;                         // 0 length, 1 address, 2 data, 3 running
	logic [23:0] blen, baddr;

	wire le = icr[5];
	wire [7:0] isr = {3'd0, host_flags_out, 1'b0, !host_rx_full, rxdf};
	function automatic logic [7:0] rbyte(input logic [2:0] a);
		case (a)
			3'd0: rbyte = icr;
			3'd1: rbyte = cvr;
			3'd2: rbyte = isr;
			3'd3: rbyte = ivr;
			3'd5: rbyte = le ? rxd[7:0] : rxd[23:16];
			3'd6: rbyte = rxd[15:8];
			3'd7: rbyte = le ? rxd[23:16] : rxd[7:0];
			default: rbyte = 8'd0;
		endcase
	endfunction
	// 16 bit access at 4 reads/writes the H byte only (gearmulator), at 6 the M and L bytes
	always_comb begin
		if (p_word) p_rdata = p_addr[2:1] == 2'd2 ? {8'd0, rbyte(3'd5)} : p_addr[2:1] == 2'd3 ? {rbyte(3'd6), rbyte(3'd7)} : {rbyte({p_addr[2:1], 1'b0}), rbyte({p_addr[2:1], 1'b1})};
		else p_rdata = {8'd0, rbyte(p_addr)};
	end

	// one entry for the DSP per cycle at most: a word, host flags or a host command
	logic        q_word, q_cmd;
	logic [23:0] q_data;
	logic [7:0]  q_vec;
	always_ff @(posedge clk) begin
		host_rx_wr <= 1'b0; host_tx_rd <= 1'b0; dsp_h_we <= 1'b0;
		if (rst) begin
			icr <= 0; cvr <= 0; ivr <= 8'h0f; txh <= 0; txm <= 0; txl <= 0; rxdf <= 0; rxd <= 0; hf_sent <= 0;
			bst <= 2'd0; dsp_rst <= 1'b1; dsp_pc <= 0;
		end else begin
			logic [7:0] b0, b1;
			logic push;
			logic [23:0] w;
			push = 1'b0; w = 24'd0;
			// writes: bytes or a word (at 4: H, at 6: M and L)
			if (p_req && p_we) begin
				logic [2:0] a0, a1;
				logic two;
				two = p_word && p_addr[2:1] != 2'd2;
				a0 = p_word ? (p_addr[2:1] == 2'd2 ? 3'd5 : {p_addr[2:1], 1'b0}) : p_addr;
				a1 = {p_addr[2:1], 1'b1};
				b0 = p_word ? (p_addr[2:1] == 2'd2 ? p_wdata[7:0] : p_wdata[15:8]) : p_wdata[7:0];
				b1 = p_wdata[7:0];
				for (int k = 0; k < 2; k++) begin
					logic [2:0] a;
					logic [7:0] d;
					a = k ? a1 : a0; d = k ? b1 : b0;
					if (k == 0 || two) case (a)
						3'd0: icr <= d;
						3'd1: begin
							cvr <= {1'b0, d[6:0]};
							if (d[7] && bst == 2'd3) begin host_rx_wr <= 1'b1; host_rx_data <= {2'b10, 16'd0, d[6:0], 1'b0}; end
						end
						3'd3: ivr <= d;
						3'd5: txh <= d;
						3'd6: txm <= d;
						3'd7: begin
							txl <= d; push = 1'b1;
							w = le ? {d, (a == a1 && two) ? b0 : txm, txh} : {txh, (a == a1 && two) ? b0 : txm, d};
						end
						default: ;
					endcase
				end
			end
			// reads: the last byte of a word takes it
			if (p_req && !p_we && rxdf) begin
				if ((p_word && p_addr[2:1] == 2'd3 && !le) || (!p_word && p_addr == 3'd7 && !le) ||
				    (le && ((p_word && p_addr[2:1] == 2'd2) || (!p_word && p_addr == 3'd5)))) rxdf <= 1'b0;
			end
			// words from the DSP
			// words from the DSP: the newest one replaces one that was not read (gearmulator gives the 68331 the newest)
			if (!host_tx_empty && !host_tx_rd && bst == 2'd3) begin rxd <= host_tx_data; rxdf <= 1'b1; host_tx_rd <= 1'b1; end
			// host flags as in-band entries
			if (bst == 2'd3 && !(p_req && p_we && p_addr[2:0] == 3'd1 && !p_word) && !push && icr[4:3] != hf_sent && !host_rx_wr) begin
				host_rx_wr <= 1'b1; host_rx_data <= {2'b01, 22'd0, icr[4:3]}; hf_sent <= icr[4:3];
			end
			// words: bootstrap or the DSP's FIFO
			if (push) begin
				case (bst)
					2'd0: begin blen <= w; bst <= 2'd1; end
					2'd1: begin baddr <= w; dsp_pc <= w; bst <= (blen == 24'd0) ? 2'd3 : 2'd2; if (blen == 24'd0) dsp_rst <= 1'b0; end
					2'd2: begin
						dsp_h_we <= 1'b1; dsp_h_addr <= baddr; dsp_h_wdata <= w; baddr <= baddr + 24'd1; blen <= blen - 24'd1;
						if (blen == 24'd1) begin bst <= 2'd3; dsp_rst <= 1'b0; end
					end
					default: begin host_rx_wr <= 1'b1; host_rx_data <= {2'b00, w}; end
				endcase
			end
			if (dsp_reset) begin bst <= 2'd0; dsp_rst <= 1'b1; rxdf <= 1'b0; end
		end
	end
endmodule
