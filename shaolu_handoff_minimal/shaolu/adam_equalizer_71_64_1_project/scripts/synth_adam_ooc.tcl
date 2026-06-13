set project_root [file normalize [file join [file dirname [info script]] ..]]
set rtl_dir [file join $project_root rtl]
set output_dir [file join $project_root outputs]
set part_name "xcvu9p-flga2104-2L-e"

file mkdir $output_dir

read_verilog -sv [file join $rtl_dir Adam_Equalizer_Core.v]
read_verilog -sv [file join $rtl_dir Adam_Equalizer_Top.v]

synth_design -top Adam_Equalizer_Top -part $part_name -mode out_of_context -flatten_hierarchy none
create_clock -name adam_equalizer_clk -period 50.000 [get_ports clk]

report_utilization -file [file join $output_dir synth_adam_ooc_utilization.rpt]
report_timing_summary -file [file join $output_dir synth_adam_ooc_timing_summary.rpt]

puts "ADAM_EQUALIZER_OOC_SYNTH_COMPLETE"
