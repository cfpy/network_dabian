set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir fixed_shinFPGA_ila_project]]
set impl_dir [file join $project_dir fixed_shinFPGA_ila.runs impl_1]
set dcp_in [file join $impl_dir Top_Wrapper_ila_verify_placed.dcp]
set routed_dcp [file join $impl_dir Top_Wrapper_ila_verify_routed.dcp]
set timing_rpt [file join $impl_dir Top_Wrapper_ila_verify_timing_summary_routed.rpt]
set route_rpt [file join $impl_dir Top_Wrapper_ila_verify_route_status.rpt]
set util_rpt [file join $impl_dir Top_Wrapper_ila_verify_utilization_routed.rpt]
set bit_src [file join $impl_dir Top_Wrapper_ila_verify.bit]
set ltx_src [file join $impl_dir Top_Wrapper_ila_verify.ltx]
set bit_dst [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_ila_verify.bit]]
set ltx_dst [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_ila_verify.ltx]]

if {![file exists $dcp_in]} {
    error "Placed checkpoint not found: $dcp_in"
}

open_checkpoint $dcp_in
puts "OPENED_CHECKPOINT=$dcp_in"

route_design
write_checkpoint -force $routed_dcp
report_route_status -file $route_rpt
report_timing_summary -file $timing_rpt
report_utilization -file $util_rpt

write_bitstream -force $bit_src
write_debug_probes -force $ltx_src

if {![file exists $bit_src]} {
    error "Bitstream not found after write_bitstream: $bit_src"
}
file copy -force $bit_src $bit_dst
puts "COPIED_BITSTREAM=$bit_dst"

if {![file exists $ltx_src]} {
    error "Debug probes file not found after write_debug_probes: $ltx_src"
}
file copy -force $ltx_src $ltx_dst
puts "COPIED_DEBUG_PROBES=$ltx_dst"
