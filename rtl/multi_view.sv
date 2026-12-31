// Text for the lower LCD line while a part of a multi is edited: "B012 SoundName" or the name and value of a setting
module multi_view (
	input  logic         clk,
	input  logic [2:0]   sel,          // as edit_val in virus_host.sv
	input  logic [10:0]  no,
	input  logic [79:0]  name,
	input  logic [6:0]   cur,
	output logic [127:0] txt
);
	logic [6:0] n, r; logic h; logic [3:0] t, u; logic sgn, neg; logic [87:0] label; logic [31:0] num; logic [7:0] bank, s;
	always_comb begin
		sgn = (sel == 3'd5 || sel == 3'd6); neg = sgn && !cur[6];
		n = (sel == 3'd0) ? no[6:0] : (sel == 3'd2) ? cur + 7'd1 : !sgn ? cur : neg ? 7'd64 - cur : cur - 7'd64;
		h = (n >= 7'd100); r = h ? n - 7'd100 : n;
		t = 4'd0; for (int i = 1; i < 10; i++) if (r >= 7'(i * 10)) t = 4'(i);
		u = 4'(r - t * 7'd10);
		s = !sgn ? " " : neg ? "-" : (n == 7'd0) ? " " : "+";
		num = h ? {" ", "1", 4'h3, t, 4'h3, u} : (t != 4'd0) ? {" ", s, 4'h3, t, 4'h3, u} : {"  ", s, 4'h3, u};
		bank = (no[10:7] <= 4'd9) ? 8'h41 + {4'd0, no[10:7]} : (no[10:7] == 4'd10) ? "U" : "?";
		case (sel)
			3'd1: label = "Volume     "; 3'd2: label = "Channel    "; 3'd3: label = "Low key    "; 3'd4: label = "High key   ";
			3'd5: label = "Transpose  "; 3'd6: label = "Detune     "; default: label = "Part       ";
		endcase
	end
	always_ff @(posedge clk)
		txt <= (sel == 3'd0) ? {bank, h ? "1" : "0", 4'h3, t, 4'h3, u, " ", name, " "} : (sel == 3'd7) ? {label, cur[0] ? "  on " : " off "} : {label, num, " "};
endmodule
