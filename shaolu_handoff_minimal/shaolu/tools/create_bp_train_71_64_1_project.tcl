set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_root [file normalize [file join $root_dir bp_train_71_64_1_project]]
set project_dir [file normalize [file join $project_root vivado_project]]
set project_name "bp_train_71_64_1"
set part_name "xcvu9p-flga2104-2L-e"
set rtl_dir [file join $project_root rtl]
set sim_dir [file join $project_root sim]
set data_dir [file join $project_root data]

proc count_lines {path} {
    set fh [open $path r]
    set count 0
    while {[gets $fh line] >= 0} {
        if {[string trim $line] ne ""} {
            incr count
        }
    }
    close $fh
    return $count
}

puts "ROOT_DIR=$root_dir"
puts "PROJECT_ROOT=$project_root"
puts "PROJECT_DIR=$project_dir"
puts "PART=$part_name"

foreach {name expected} {
    w1_init.mem 4544
    w2_init.mem 64
    b1_init.mem 64
    b2_init.mem 1
    w1_expected.mem 4544
    w2_expected.mem 64
    b1_expected.mem 64
    b2_expected.mem 1
    x_train_packed.mem 64
    y_train.mem 64
    trace_output_before.mem 4
    trace_delta2.mem 4
    trace_w2_0_after.mem 4
    trace_b2_after.mem 4
    trace_w1_0_after.mem 4
} {
    set path [file join $data_dir $name]
    if {![file exists $path]} {
        error "Missing generated data file: $path"
    }
    set actual [count_lines $path]
    puts "DATA_COUNT $name actual=$actual expected=$expected"
    if {$actual != $expected} {
        error "Unexpected line count for $name: actual=$actual expected=$expected"
    }
}

if {[file exists $project_dir]} {
    file delete -force $project_dir
}
file mkdir $project_dir

create_project -force $project_name $project_dir -part $part_name
set_property target_language Verilog [current_project]
set_property default_lib xil_defaultlib [current_project]

add_files -fileset sources_1 [list \
    [file join $rtl_dir BP_Train_Core.v] \
    [file join $rtl_dir BP_Train_Top.v] \
]
set_property top BP_Train_Top [current_fileset]

add_files -fileset sim_1 [list [file join $sim_dir BP_Train_tb.v]]
set_property top BP_Train_tb [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

puts "PROJECT_CREATED=[file join $project_dir ${project_name}.xpr]"
