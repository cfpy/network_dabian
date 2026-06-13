set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir fixed_shinFPGA_nopblock_project]]
set project_file [file normalize [file join $project_dir fixed_shinFPGA_nopblock.xpr]]

if {![file exists $project_file]} {
    error "Project not found: $project_file"
}

open_project $project_file
puts "PROJECT=[current_project]"
puts "PART=[get_property PART [current_project]]"
puts "TOP=[get_property top [current_fileset]]"

reset_run synth_1
launch_runs synth_1 -jobs 8
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "SYNTH_STATUS=$synth_status"
if {![string match "*Complete*" $synth_status]} {
    error "Synthesis did not complete: $synth_status"
}

reset_run impl_1
launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "IMPL_STATUS=$impl_status"
if {![string match "*Complete*" $impl_status]} {
    error "Implementation/bitstream did not complete: $impl_status"
}

set bit_file [file normalize [file join $project_dir fixed_shinFPGA_nopblock.runs impl_1 Top_Wrapper.bit]]
set out_bit [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_led_debug.bit]]
file copy -force $bit_file $out_bit
puts "BIT_FILE=$bit_file"
puts "COPIED_BIT_FILE=$out_bit"
