set project_root [file normalize [file join [file dirname [info script]] ..]]
set rtl_dir [file join $project_root rtl]
set output_dir [file join $project_root outputs]
set part_name "xcvu9p-flga2104-2L-e"

file mkdir $output_dir

read_verilog -sv [file join $rtl_dir Adam_Equalizer_Core_v7.v]
read_verilog -sv [file join $rtl_dir Adam_Equalizer_Top_v7.v]

synth_design -top Adam_Equalizer_Top_v7 -part $part_name -mode out_of_context -flatten_hierarchy none
create_clock -name adam_equalizer_v7_clk -period 50.000 [get_ports clk]

report_utilization -file [file join $output_dir synth_adam_v7_ooc_utilization.rpt]
report_timing_summary -file [file join $output_dir synth_adam_v7_ooc_timing_summary.rpt]

puts "ADAM_EQUALIZER_v7_OOC_SYNTH_COMPLETE"
