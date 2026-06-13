set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_root [file normalize [file join $root_dir bp_train_71_64_1_project]]
set rtl_dir [file join $project_root rtl]
set output_dir [file join $project_root outputs]
set part_name "xcvu9p-flga2104-2L-e"

file mkdir $output_dir

read_verilog [file join $rtl_dir BP_Train_Core.v]
read_verilog [file join $rtl_dir BP_Train_Top.v]

synth_design -top BP_Train_Top -part $part_name -mode out_of_context
create_clock -name bp_train_clk -period 20.000 [get_ports clk]

report_utilization -file [file join $output_dir synth_ooc_utilization.rpt]
report_timing_summary -delay_type min_max -max_paths 20 -file [file join $output_dir synth_ooc_timing_summary.rpt]
write_checkpoint -force [file join $output_dir bp_train_71_64_1_ooc_synth.dcp]

puts "BP_TRAIN_OOC_SYNTH_COMPLETE"
