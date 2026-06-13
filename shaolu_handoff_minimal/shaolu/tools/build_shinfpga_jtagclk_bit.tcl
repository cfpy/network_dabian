set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_file [file normalize [file join $root_dir shinFPGA_rebuild_project shinFPGA_rebuild.xpr]]

if {![file exists $project_file]} {
    error "Project not found: $project_file. Run tools/create_shinfpga_jtagclk_project.tcl first."
}

open_project $project_file

puts "PROJECT=[current_project]"
puts "PART=[get_property PART [current_project]]"
puts "TOP=[get_property top [current_fileset]]"

launch_runs synth_1 -jobs 8
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "SYNTH_STATUS=$synth_status"
if {![string match "*Complete*" $synth_status]} {
    error "Synthesis did not complete: $synth_status"
}

launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "IMPL_STATUS=$impl_status"
if {![string match "*Complete*" $impl_status]} {
    error "Implementation/bitstream did not complete: $impl_status"
}

open_run impl_1
puts "BITSTREAM.STARTUP.DONE_CYCLE=[get_property BITSTREAM.STARTUP.DONE_CYCLE [current_design]]"
puts "BITSTREAM.STARTUP.GTS_CYCLE=[get_property BITSTREAM.STARTUP.GTS_CYCLE [current_design]]"
puts "BITSTREAM.STARTUP.GWE_CYCLE=[get_property BITSTREAM.STARTUP.GWE_CYCLE [current_design]]"
puts "BITSTREAM.STARTUP.LCK_CYCLE=[get_property BITSTREAM.STARTUP.LCK_CYCLE [current_design]]"
puts "BITSTREAM.STARTUP.MATCH_CYCLE=[get_property BITSTREAM.STARTUP.MATCH_CYCLE [current_design]]"
puts "BITSTREAM.GENERAL.COMPRESS=[get_property BITSTREAM.GENERAL.COMPRESS [current_design]]"

set bit_file [file normalize [file join $root_dir shinFPGA_rebuild_project shinFPGA_rebuild.runs impl_1 Top_Wrapper.bit]]
puts "BIT_FILE=$bit_file"
