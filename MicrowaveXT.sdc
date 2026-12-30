derive_pll_clocks
derive_clock_uncertainty

# core specific constraints

# the CPU32 steps on every second clock (clock enable)
set_multicycle_path -setup -end 2 -from [get_registers {*|cpu32:cpu|*}] -to [get_registers {*|cpu32:cpu|*}]
set_multicycle_path -hold -end 1 -from [get_registers {*|cpu32:cpu|*}] -to [get_registers {*|cpu32:cpu|*}]
