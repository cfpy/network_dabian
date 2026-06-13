set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir lightdata_real_0p5km_0dbm_ila_project]]
set project_name "lightdata_real_0p5km_0dbm_ila"
set project_file [file join $project_dir ${project_name}.xpr]
set output_dir [file join $project_dir outputs]
set bit_src [file join $project_dir ${project_name}.runs impl_1 Top_Wrapper_ila_verify.bit]
set ltx_src [file join $project_dir ${project_name}.runs impl_1 Top_Wrapper_ila_verify.ltx]
set bit_dst [file join $output_dir Top_Wrapper_lightdata_real_0p5km_0dbm_ila.bit]
set ltx_dst [file join $output_dir Top_Wrapper_lightdata_real_0p5km_0dbm_ila.ltx]

if {![file exists $project_file]} {
    error "Project not found: $project_file"
}

file mkdir $output_dir

puts "SHORT_ROOT=$root_dir"
puts "PROJECT_FILE=$project_file"

open_project $project_file
set synth_status [get_property STATUS [get_runs synth_1]]
puts "SYNTH_STATUS=$synth_status"
if {[string first "Complete" $synth_status] < 0} {
    error "synth_1 is not complete; run full build first. status=$synth_status"
}

reset_run impl_1
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "IMPL_STATUS=$impl_status"
if {[string first "Complete" $impl_status] < 0} {
    error "impl_1 did not complete: $impl_status"
}

open_run impl_1
report_route_status -file [file join $output_dir route_status.rpt]
report_timing_summary -delay_type min_max -report_unconstrained -check_timing_verbose -max_paths 20 -file [file join $output_dir timing_summary.rpt]
report_utilization -file [file join $output_dir utilization_summary.rpt]
report_utilization -hierarchical -file [file join $output_dir utilization_hierarchical.rpt]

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
puts "write_bitstream Complete!"
