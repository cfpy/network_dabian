set root_dir [file normalize [file join [file dirname [info script]] ..]]
set dcp_in [file join $root_dir fixed_shinFPGA_ila_project fixed_shinFPGA_ila.runs impl_1 Top_Wrapper_ila_verify_routed_holdfix.dcp]
set rpt [file join $root_dir fixed_shinFPGA_ila_project fixed_shinFPGA_ila.runs impl_1 Top_Wrapper_ila_verify_hold_paths.rpt]

if {![file exists $dcp_in]} {
    error "Checkpoint not found: $dcp_in"
}
open_checkpoint $dcp_in
report_timing -hold -max_paths 20 -nworst 20 -slack_lesser_than 0.1 -file $rpt
puts "WROTE_HOLD_REPORT=$rpt"
