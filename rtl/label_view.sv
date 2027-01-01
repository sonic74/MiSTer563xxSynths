// Labels of both screens: a layer with text and keys in cells of 8 x 14 pixels, columns from x = 0, rows at any height (combinational from h and v two clocks after they change,
// ce_pix comes every third clock at the earliest). Texts, styles, font: tools/gen/gen_labels.py
module label_view #(parameter bit MW = 1'b0) (
	input  logic        clk,
	input  logic [9:0]  h, v,
	input  logic        shift,                // Microwave: Shift is held, other functions of F1-F5
	input  logic        off,                  // Microwave: the front panel does not react (demo song)
	input  logic        hide,                 // no program keys in the lowest line, a message is there
	input  logic [31:0] leds,                 // Microwave
	output logic        on,
	output logic [23:0] rgb
);
	(* ramstyle = "M10K" *) logic [7:0] font [2048];
	`include "label_font.svh"
	logic [3:0] row, y; logic vis;
	localparam logic [9:0] YM [11] = '{10'd13, 10'd46, 10'd61, 10'd76, 10'd94, 10'd109, 10'd123, 10'd1000, 10'd1000, 10'd1000, 10'd455};
	localparam logic [9:0] YV [11] = '{10'd29, 10'd65, 10'd81, 10'd1000, 10'd1000, 10'd1000, 10'd1000, 10'd1000, 10'd1000, 10'd1000, 10'd455};
	always_ff @(posedge clk) begin
		vis <= 1'b0;
		for (int i = 0; i < 11; i++) if (v >= (MW ? YM[i] : YV[i]) && v < (MW ? YM[i] : YV[i]) + 10'd14 && !(i == 10 && hide)) begin
			vis <= 1'b1; row <= (MW && i == 6 && shift) ? 4'd11 : 4'(i); y <= 4'(v - (MW ? YM[i] : YV[i]));
		end
	end
	logic [9:0] tq; logic [7:0] fq; logic [2:0] st; logic lit, green;
	generate
		if (MW) begin : g_mw
			(* ramstyle = "M10K" *) logic [9:0] txt [2048];
			`include "mw_labels.svh"
			always_ff @(posedge clk) tq <= txt[{row, h[9:3]}];
		end else begin : g_virus
			(* ramstyle = "M10K" *) logic [9:0] txt [2048];
			`include "virus_labels.svh"
			always_ff @(posedge clk) tq <= txt[{row, h[9:3]}];
		end
	endgenerate
	always_ff @(posedge clk) begin
		fq <= font[{tq[9:7] == 3'd4 ? 7'd0 : tq[6:0], y}]; st <= tq[9:7];
		lit <= leds[tq[4:0]]; green <= tq[4:0] == 5'd0;
	end
	wire pix = fq[3'd7 - h[2:0]];
	wire dark = off && row != 4'd10 && row != 4'd0;
	always_comb begin
		on = vis && (pix || st == 3'd2 || st == 3'd5); rgb = 24'd0;
		case (st)
			3'd0: rgb = dark ? 24'h484c60 : 24'hd8def0;                                                       // text
			3'd1: rgb = dark ? 24'h484c60 : 24'h848ca8;                                                       // grey
			3'd2: rgb = dark ? (pix ? 24'h686c80 : 24'h282c3c) : pix ? 24'hffffff : 24'h464e6c;               // key
			3'd3: rgb = dark ? 24'h282c3c : 24'h464e6c;
			3'd4: rgb = green ? (lit ? 24'h30f040 : 24'h103010) : lit ? 24'hff3020 : 24'h381412;
			3'd5: rgb = dark ? (pix ? 24'h686c80 : 24'h282c3c) : shift ? (pix ? 24'h081020 : 24'h40d0ff) : pix ? 24'hffffff : 24'h464e6c;
			3'd6: rgb = dark ? 24'h282c3c : shift ? 24'h40d0ff : 24'h464e6c;
			default: rgb = 24'h40d0ff;
		endcase
	end
endmodule
