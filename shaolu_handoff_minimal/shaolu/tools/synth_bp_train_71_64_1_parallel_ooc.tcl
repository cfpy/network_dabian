set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_root [file normalize [file join $root_dir bp_train_71_64_1_parallel_project]]
set rtl_dir [file join $project_root rtl]
set output_dir [file join $project_root outputs]
set part_name "xcvu9p-flga2104-2L-e"

file mkdir $output_dir

read_verilog -sv [file join $rtl_dir BP_Train_Core_Parallel.v]
read_verilog -sv [file join $rtl_dir BP_Train_Top_Parallel.v]

synth_design -top BP_Train_Top_Parallel -part $part_name -mode out_of_context -flatten_hierarchy none
create_clock -name bp_train_parallel_clk -period 50.000 [get_ports clk]

report_utilization -file [file join $output_dir synth_parallel_ooc_utilization.rpt]

puts "BP_TRAIN_PARALLEL_OOC_SYNTH_COMPLETE"
