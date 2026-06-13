set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_root [file normalize [file join $root_dir bp_train_71_64_1_project]]
set project_dir [file normalize [file join $project_root vivado_project]]
set project_name "bp_train_71_64_1"
set project_file [file join $project_dir ${project_name}.xpr]
set output_dir [file join $project_root outputs]
set result_file [file join $output_dir bp_train_sim_result.txt]

if {![file exists $project_file]} {
    error "Project not found: $project_file"
}

file mkdir $output_dir
if {[file exists $result_file]} {
    file delete -force $result_file
}

open_project $project_file

set_property top BP_Train_tb [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {all} -objects [get_filesets sim_1]
launch_simulation
run all
close_sim

if {![file exists $result_file]} {
    error "Simulation result file was not written: $result_file"
}

set fh [open $result_file r]
set result_text [read $fh]
close $fh
puts "SIM_RESULT_BEGIN"
puts $result_text
puts "SIM_RESULT_END"
if {[string first "status=PASS" $result_text] < 0} {
    error "BP training simulation failed; see $result_file"
}

reset_run synth_1
launch_runs synth_1 -jobs 8
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "SYNTH_STATUS=$synth_status"
if {[string first "Complete" $synth_status] < 0} {
    error "synth_1 did not complete: $synth_status"
}

open_run synth_1
report_utilization -file [file join $output_dir synth_utilization.rpt]
report_timing_summary -delay_type min_max -max_paths 20 -file [file join $output_dir synth_timing_summary.rpt]

puts "BP_TRAIN_SIM_AND_SYNTH_COMPLETE"
