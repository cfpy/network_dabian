set proj_dir "C:/Users/19145/Desktop/dc/shaolu/adam_equalizer_71_64_1_project"
set out_dir "$proj_dir/outputs"
file mkdir $out_dir

read_verilog -sv "$proj_dir/rtl/Adam_Equalizer_Core_v10.v"
read_verilog -sv "$proj_dir/rtl/Adam_Equalizer_Top_v10.v"

synth_design -top Adam_Equalizer_Top_v10 -part xcvu9p-flga2104-2L-e -mode out_of_context

report_utilization -file "$out_dir/synth_adam_v10_ooc_utilization.rpt"
report_timing_summary -file "$out_dir/synth_adam_v10_ooc_timing_summary.rpt"

puts "SYNTH_ADAM_V10_OOC_DONE"
