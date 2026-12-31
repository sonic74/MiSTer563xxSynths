// User LED: flashes for received MIDI, on top of a steady signal ("base", e.g. changes not saved yet): base off = flashes on, base on = flashes off.
// Clock and active sensing do not count. Every flash is followed by a pause of the same length (58 ms at 72 MHz), so that dense MIDI does not look like the steady signal.
module midi_led #(parameter int BITS = 23) (
	input  logic       clk,
	input  logic       valid,            // one clock per byte
	input  logic [7:0] data,
	input  logic       base,
	output logic       led
);
	logic [BITS-1:0] t;
	initial t = '0;
	always_ff @(posedge clk) begin
		if (t != 0) t <= t - 1'd1;
		else if (valid && data < 8'hf8) t <= '1;
		led <= base ^ t[BITS-1];
	end
endmodule
