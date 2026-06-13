set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir fixed_shinFPGA_ila_project]]
set impl_dir [file join $project_dir fixed_shinFPGA_ila.runs impl_1]
set dcp_in [file join $impl_dir Top_Wrapper_ila_verify_routed.dcp]
set holdfix_dcp [file join $impl_dir Top_Wrapper_ila_verify_routed_holdfix.dcp]
set timing_rpt [file join $impl_dir Top_Wrapper_ila_verify_timing_summary_holdfix.rpt]
set route_rpt [file join $impl_dir Top_Wrapper_ila_verify_route_status_holdfix.rpt]
set bit_src [file join $impl_dir Top_Wrapper_ila_verify.bit]
set ltx_src [file join $impl_dir Top_Wrapper_ila_verify.ltx]
set bit_dst [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_ila_verify.bit]]
set ltx_dst [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_ila_verify.ltx]]

if {![file exists $dcp_in]} {
    error "Routed checkpoint not found: $dcp_in"
}

open_checkpoint $dcp_in
puts "OPENED_CHECKPOINT=$dcp_in"

set rc [catch {phys_opt_design -directive AggressiveHoldFix} msg]
if {$rc != 0} {
    puts "AGGRESSIVE_HOLD_FIX_FAILED=$msg"
    set rc2 [catch {phys_opt_design -hold_fix} msg2]
    if {$rc2 != 0} {
        error "No hold-fix phys_opt_design mode succeeded. hold_fix_error=$msg2"
    }
}

route_design
write_checkpoint -force $holdfix_dcp
report_route_status -file $route_rpt
report_timing_summary -file $timing_rpt

write_bitstream -force $bit_src
write_debug_probes -force $ltx_src

if {![file exists $bit_src]} {
    error "Bitstream not found after hold-fix write_bitstream: $bit_src"
}
file copy -force $bit_src $bit_dst
puts "COPIED_BITSTREAM=$bit_dst"

if {![file exists $ltx_src]} {
    error "Debug probes file not found after hold-fix write_debug_probes: $ltx_src"
}
file copy -force $ltx_src $ltx_dst
puts "COPIED_DEBUG_PROBES=$ltx_dst"
