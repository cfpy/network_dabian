set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir fixed_shinFPGA_ila_project]]
set project_file [file join $project_dir fixed_shinFPGA_ila.xpr]
set bit_src [file join $project_dir fixed_shinFPGA_ila.runs impl_1 Top_Wrapper_ila_verify.bit]
set ltx_src [file join $project_dir fixed_shinFPGA_ila.runs impl_1 Top_Wrapper_ila_verify.ltx]
set bit_dst [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_ila_verify.bit]]
set ltx_dst [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_ila_verify.ltx]]

if {![file exists $project_file]} {
    error "Project not found: $project_file"
}

open_project $project_file
reset_run synth_1
reset_run impl_1

launch_runs synth_1 -jobs 8
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "SYNTH_STATUS=$synth_status"
if {[string first "Complete" $synth_status] < 0} {
    error "synth_1 did not complete: $synth_status"
}

launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "IMPL_STATUS=$impl_status"
if {[string first "Complete" $impl_status] < 0} {
    error "impl_1 did not complete: $impl_status"
}

if {![file exists $bit_src]} {
    error "Bitstream not found: $bit_src"
}
file copy -force $bit_src $bit_dst
puts "COPIED_BITSTREAM=$bit_dst"

if {![file exists $ltx_src]} {
    error "Debug probes file not found: $ltx_src"
}
file copy -force $ltx_src $ltx_dst
puts "COPIED_DEBUG_PROBES=$ltx_dst"
