project_open cpu
create_timing_netlist
read_sdc
update_timing_netlist
foreach_in_collection p [get_timing_paths -setup -npaths 3000 -nworst 1] {
  regsub -all {\[[0-9]+\]|~[A-Za-z0-9_]+|_OTERM[0-9]+|cpu32:cpu\|} [get_node_info -name [get_path_info $p -from]] "" f
  regsub -all {\[[0-9]+\]|~[A-Za-z0-9_]+|_OTERM[0-9]+|cpu32:cpu\|} [get_node_info -name [get_path_info $p -to]] "" t
  set k "$f -> $t"; if {![info exists w($k)]} { set w($k) [get_path_info $p -slack]; lappend o $k }
}
foreach k [lrange $o 0 40] { puts "GROUP $w($k) $k" }
report_timing -setup -npaths 1 -detail full_path -file worst.txt
project_close
