set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir fixed_shinFPGA_ila_project]]
set impl_dir [file join $project_dir fixed_shinFPGA_ila.runs impl_1]
set dcp_in [file join $impl_dir Top_Wrapper_ila_verify_placed.dcp]
set routed_dcp [file join $impl_dir Top_Wrapper_ila_verify_routed_explore.dcp]
set holdfix_dcp [file join $impl_dir Top_Wrapper_ila_verify_routed_explore_holdfix.dcp]
set timing_rpt [file join $impl_dir Top_Wrapper_ila_verify_timing_summary_explore.rpt]
set route_rpt [file join $impl_dir Top_Wrapper_ila_verify_route_status_explore.rpt]
set bit_src [file join $impl_dir Top_Wrapper_ila_verify_explore.bit]
set ltx_src [file join $impl_dir Top_Wrapper_ila_verify_explore.ltx]
set bit_dst [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_ila_verify.bit]]
set ltx_dst [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_ila_verify.ltx]]

if {![file exists $dcp_in]} {
    error "Placed checkpoint not found: $dcp_in"
}

open_checkpoint $dcp_in
puts "OPENED_CHECKPOINT=$dcp_in"

set rc [catch {route_design -directive Explore} msg]
if {$rc != 0} {
    puts "ROUTE_EXPLORE_FAILED=$msg"
    route_design
}
write_checkpoint -force $routed_dcp

phys_opt_design -hold_fix
write_checkpoint -force $holdfix_dcp

report_route_status -file $route_rpt
report_timing_summary -file $timing_rpt

set hold_violations [get_timing_paths -hold -max_paths 20 -slack_lesser_than 0]
puts "HOLD_VIOLATION_COUNT=[llength $hold_violations]"
if {[llength $hold_violations] > 0} {
    set worst_hold [get_property SLACK [lindex $hold_violations 0]]
    puts "WORST_HOLD_SLACK=$worst_hold"
}

write_bitstream -force $bit_src
write_debug_probes -force $ltx_src

if {![file exists $bit_src]} {
    error "Explore bitstream not found: $bit_src"
}
if {![file exists $ltx_src]} {
    error "Explore debug probes file not found: $ltx_src"
}

if {[llength $hold_violations] == 0} {
    file copy -force $bit_src $bit_dst
    file copy -force $ltx_src $ltx_dst
    puts "COPIED_TIMING_CLEAN_BITSTREAM=$bit_dst"
    puts "COPIED_TIMING_CLEAN_DEBUG_PROBES=$ltx_dst"
} else {
    puts "EXPLORE_OUTPUT_LEFT_UNCOPIED=$bit_src"
}
