project_open dsp
create_timing_netlist
read_sdc
update_timing_netlist
set n 0
foreach_in_collection p [get_timing_paths -setup -npaths 3000 -nworst 1] {
  regsub -all {\[[0-9]+\]|~[A-Za-z0-9_]+|_OTERM[0-9]+|dsp56303:|dsp56k_core:|dsp56303_periph:|dsp_mem:} [get_node_info -name [get_path_info $p -from]] "" f
  regsub -all {\[[0-9]+\]|~[A-Za-z0-9_]+|_OTERM[0-9]+|dsp56303:|dsp56k_core:|dsp56303_periph:|dsp_mem:} [get_node_info -name [get_path_info $p -to]] "" t
  regsub {altsyncram:ram.*} $f "ram" f; regsub {altsyncram:ram.*} $t "ram" t
  set k "$f -> $t"; if {![info exists w($k)]} { set w($k) [get_path_info $p -slack]; lappend o $k }
}
foreach k [lrange $o 0 45] { puts "GROUP $w($k) $k" }
report_timing -setup -npaths 1 -detail full_path -file worst.txt
project_close
