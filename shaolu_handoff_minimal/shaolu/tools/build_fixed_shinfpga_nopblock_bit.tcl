set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir fixed_shinFPGA_nopblock_project]]
set project_file [file normalize [file join $project_dir fixed_shinFPGA_nopblock.xpr]]

if {![file exists $project_file]} {
    error "Project not found: $project_file. Run tools/create_fixed_shinfpga_nopblock_project.tcl first."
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

open_run synth_1
set hb_cells [get_cells -quiet -hier *heartbeat_cnt*]
set led_cells [get_cells -quiet -hier *tx_result_led*]
puts "POST_SYNTH_HEARTBEAT_CELL_COUNT=[llength $hb_cells]"
puts "POST_SYNTH_LED_RELATED_CELL_COUNT=[llength $led_cells]"

reset_run impl_1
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

foreach prop {STATS.WNS STATS.TNS STATS.WHS STATS.THS STATS.TPWS} {
    if {![catch {set val [get_property $prop [get_runs impl_1]]}]} {
        puts "$prop=$val"
    }
}

set reports_dir [file join $project_dir reports]
file mkdir $reports_dir
report_timing_summary -file [file join $reports_dir timing_summary.rpt] -warn_on_violation
report_utilization -file [file join $reports_dir utilization.rpt]
report_drc -file [file join $reports_dir drc.rpt]
report_io -file [file join $reports_dir io.rpt]

set hb_cells_impl [get_cells -quiet -hier *heartbeat_cnt*]
set led_cells_impl [get_cells -quiet -hier *tx_result_led*]
puts "POST_IMPL_HEARTBEAT_CELL_COUNT=[llength $hb_cells_impl]"
puts "POST_IMPL_LED_RELATED_CELL_COUNT=[llength $led_cells_impl]"

foreach port_name {tx_result_led[0] tx_result_led[1] tx_result_led[2] tx_result_led[3] tx_result_led[4] tx_result_led[5] tx_result_led[6] tx_result_led[7]} {
    set p [get_ports -quiet $port_name]
    if {[llength $p] > 0} {
        puts "LED_PORT $port_name PACKAGE_PIN=[get_property PACKAGE_PIN $p] IOSTANDARD=[get_property IOSTANDARD $p]"
    }
}

set bit_file [file normalize [file join $project_dir fixed_shinFPGA_nopblock.runs impl_1 Top_Wrapper.bit]]
set out_bit [file normalize [file join $root_dir fixed shinFPGA Top_Wrapper_nopblock_rebuild.bit]]
if {[file exists $bit_file]} {
    file copy -force $bit_file $out_bit
}
puts "BIT_FILE=$bit_file"
puts "COPIED_BIT_FILE=$out_bit"
puts "REPORTS_DIR=[file normalize $reports_dir]"
