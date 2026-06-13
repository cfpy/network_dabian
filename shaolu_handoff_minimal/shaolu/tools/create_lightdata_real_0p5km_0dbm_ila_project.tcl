set root_dir [file normalize [file join [file dirname [info script]] ..]]
set fixed_root [file normalize [file join $root_dir fixed shinFPGA]]
set project_dir [file normalize [file join $root_dir lightdata_real_0p5km_0dbm_ila_project]]
set project_name "lightdata_real_0p5km_0dbm_ila"
set part_name "xcvu9p-flga2104-2L-e"

set src_probe [glob -nocomplain [file join $fixed_root shinFPGA.srcs sources_1 imports * Top_Wrapper_ila_verify.v]]
if {[llength $src_probe] == 0} {
    error "Cannot locate Top_Wrapper_ila_verify.v under fixed/shinFPGA/shinFPGA.srcs/sources_1/imports"
}
set src_dir [file normalize [file dirname [lindex $src_probe 0]]]
set mem_dir [file normalize [file join $root_dir lightdata_fpga_mem real_0p5km_0dbm_60000]]
set xdc_src [file normalize [file join $fixed_root shinFPGA.srcs constrs_1 new timing.xdc]]
set gen_src_dir [file join $project_dir local_sources]
set summary_file [file join $mem_dir selection_summary.txt]

proc to_forward_slash {path} {
    return [string map {\\ /} $path]
}

proc count_lines {path} {
    set fh [open $path r]
    set count 0
    while {[gets $fh line] >= 0} {
        incr count
    }
    close $fh
    return $count
}

proc read_key_value {path key} {
    set fh [open $path r]
    set value ""
    while {[gets $fh line] >= 0} {
        if {[regexp "^${key}=(.+)$" $line -> found]} {
            set value [string trim $found]
            break
        }
    }
    close $fh
    return $value
}

if {![file exists $summary_file]} {
    error "Missing selection summary: $summary_file"
}
set classifier_mode [read_key_value $summary_file classifier_mode]
set selected_strategy [read_key_value $summary_file selected_strategy]
if {$classifier_mode eq ""} {
    error "classifier_mode not found in $summary_file"
}

puts "ROOT_DIR=$root_dir"
puts "FIXED_ROOT=$fixed_root"
puts "PROJECT_DIR=$project_dir"
puts "PART=$part_name"
puts "SOURCE_DIR=$src_dir"
puts "MEM_DIR=$mem_dir"
puts "SELECTED_STRATEGY=$selected_strategy"
puts "CLASSIFIER_MODE=$classifier_mode"
puts "CONSTRAINT_SOURCE=$xdc_src"

foreach {name expected} {
    w1.mem 4544
    w2.mem 64
    b1.mem 64
    b2.mem 1
    x_valid_packed.mem 60000
    y_pred_packed.mem 60000
    y_valid_packed.mem 60000
} {
    set path [file join $mem_dir $name]
    if {![file exists $path]} {
        error "Missing mem file: $path"
    }
    set actual [count_lines $path]
    puts "MEM_COUNT $name actual=$actual expected=$expected"
    if {$actual != $expected} {
        error "Unexpected line count for $name: actual=$actual expected=$expected"
    }
}

if {[file exists $project_dir]} {
    set expected_parent [file normalize $root_dir]
    set actual_parent [file normalize [file dirname $project_dir]]
    if {$actual_parent ne $expected_parent || [file tail $project_dir] ne "lightdata_real_0p5km_0dbm_ila_project"} {
        error "Refusing to clean unexpected project directory: $project_dir"
    }
    file delete -force $project_dir
}

file mkdir $project_dir
file mkdir $gen_src_dir

set design_files {
    AdderTree.v
    FP.v
    Layer.v
    Multiplier.v
    Network.v
    Neuron.v
    ReLU.v
    SaturationAdder.v
    sigmoid.v
    Top_Wrapper_ila_verify.v
}

foreach f $design_files {
    if {$f eq "FP.v"} {
        set in_file [file join $root_dir tools FP_lightdata.v]
    } elseif {$f eq "Top_Wrapper_ila_verify.v"} {
        set in_file [file join $root_dir tools Top_Wrapper_lightdata_ila_verify.v]
    } else {
        set in_file [file join $src_dir $f]
    }
    set out_file [file join $gen_src_dir $f]
    if {![file exists $in_file]} {
        error "Missing source file: $in_file"
    }
    set fh [open $in_file r]
    set data [read $fh]
    close $fh

    regsub -all {parameter CLASSIFIER_MODE[ \t]*=[ \t]*[0-9]+} $data "parameter CLASSIFIER_MODE   = $classifier_mode" data

    if {$f eq "FP.v"} {
        set data [string map [list \
            {"w1.mem"} "\"[to_forward_slash [file join $mem_dir w1.mem]]\"" \
            {"w2.mem"} "\"[to_forward_slash [file join $mem_dir w2.mem]]\"" \
            {"b1.mem"} "\"[to_forward_slash [file join $mem_dir b1.mem]]\"" \
            {"b2.mem"} "\"[to_forward_slash [file join $mem_dir b2.mem]]\"" \
        ] $data]
    }

    if {$f eq "Top_Wrapper_ila_verify.v"} {
        set data [string map [list \
            {"x_valid_packed.mem"} "\"[to_forward_slash [file join $mem_dir x_valid_packed.mem]]\"" \
            {"y_pred_packed.mem"} "\"[to_forward_slash [file join $mem_dir y_pred_packed.mem]]\"" \
            {"y_valid_packed.mem"} "\"[to_forward_slash [file join $mem_dir y_valid_packed.mem]]\"" \
        ] $data]
    }

    set fh [open $out_file w]
    puts -nonewline $fh $data
    close $fh
}

set xdc_file [file join $project_dir timing_ila.xdc]
set in_fh [open $xdc_src r]
set out_fh [open $xdc_file w]
while {[gets $in_fh line] >= 0} {
    if {[string match -nocase {*pblock*} $line]} {
        puts $out_fh "# Removed for lightdata ILA no-pblock rebuild: $line"
    } else {
        puts $out_fh $line
    }
}
close $in_fh
close $out_fh

create_project -force $project_name $project_dir -part $part_name
set_property target_language Verilog [current_project]
set_property default_lib xil_defaultlib [current_project]

add_files -fileset sources_1 [glob -nocomplain [file join $gen_src_dir *.v]]
set_property top Top_Wrapper_ila_verify [current_fileset]

create_ip -name clk_wiz -vendor xilinx.com -library ip -version 6.0 -module_name clk_wiz_0
set clk_ip [get_ips clk_wiz_0]
set requested_config {
    CONFIG.PRIM_IN_FREQ 300.000
    CONFIG.CLKOUT1_REQUESTED_OUT_FREQ 100.000
    CONFIG.USE_LOCKED true
    CONFIG.USE_RESET true
    CONFIG.RESET_TYPE ACTIVE_HIGH
    CONFIG.PRIMITIVE MMCM
}
set ip_props [list_property $clk_ip]
foreach {prop value} $requested_config {
    if {[lsearch -exact $ip_props $prop] >= 0} {
        set_property $prop $value $clk_ip
        puts "CLK_WIZ_CONFIG $prop=$value"
    } else {
        puts "CLK_WIZ_CONFIG_SKIPPED $prop"
    }
}
generate_target all $clk_ip
export_ip_user_files -of_objects $clk_ip -no_script -sync -force -quiet

create_ip -name ila -vendor xilinx.com -library ip -module_name ila_0
set ila_ip [get_ips ila_0]
set ila_config {
    CONFIG.C_NUM_OF_PROBES 16
    CONFIG.C_DATA_DEPTH 4096
    CONFIG.C_TRIGIN_EN false
    CONFIG.C_TRIGOUT_EN false
    CONFIG.C_PROBE0_WIDTH 1
    CONFIG.C_PROBE1_WIDTH 16
    CONFIG.C_PROBE2_WIDTH 2
    CONFIG.C_PROBE3_WIDTH 2
    CONFIG.C_PROBE4_WIDTH 1
    CONFIG.C_PROBE5_WIDTH 16
    CONFIG.C_PROBE6_WIDTH 2
    CONFIG.C_PROBE7_WIDTH 1
    CONFIG.C_PROBE8_WIDTH 32
    CONFIG.C_PROBE9_WIDTH 16
    CONFIG.C_PROBE10_WIDTH 1
    CONFIG.C_PROBE11_WIDTH 1
    CONFIG.C_PROBE12_WIDTH 1
    CONFIG.C_PROBE13_WIDTH 8
    CONFIG.C_PROBE14_WIDTH 852
    CONFIG.C_PROBE15_WIDTH 32
}
set ila_props [list_property $ila_ip]
foreach {prop value} $ila_config {
    if {[lsearch -exact $ila_props $prop] >= 0} {
        set_property $prop $value $ila_ip
        puts "ILA_CONFIG $prop=$value"
    } else {
        puts "ILA_CONFIG_SKIPPED $prop"
    }
}
generate_target all $ila_ip
export_ip_user_files -of_objects $ila_ip -no_script -sync -force -quiet

add_files -fileset constrs_1 $xdc_file
update_compile_order -fileset sources_1

puts "PROJECT_CREATED=[file join $project_dir ${project_name}.xpr]"
puts "LOCAL_SOURCES=$gen_src_dir"
puts "CONSTRAINTS=$xdc_file"
