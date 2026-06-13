set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir shinFPGA_rebuild_project]]
set project_name "shinFPGA_rebuild"
set part_name "xcvu9p_CIV-flga2104-1-i"

set src_probe [glob -nocomplain [file join $root_dir shinFPGA shinFPGA.srcs sources_1 imports * AdderTree.v]]
if {[llength $src_probe] == 0} {
    error "Cannot locate RTL source directory under shinFPGA/shinFPGA.srcs/sources_1/imports"
}
set src_dir [file normalize [file dirname [lindex $src_probe 0]]]
set mem_dir [file normalize [file join $root_dir shinFPGA mem]]
set ip_xci [file normalize [file join $root_dir shinFPGA shinFPGA.srcs sources_1 ip clk_wiz_0 clk_wiz_0.xci]]
set gen_src_dir [file join $project_dir local_sources]
set constr_dir [file join $project_dir constraints]

proc to_forward_slash {path} {
    return [string map {\\ /} $path]
}

puts "ROOT_DIR=$root_dir"
puts "PROJECT_DIR=$project_dir"
puts "PART=$part_name"

file mkdir $project_dir
file mkdir $gen_src_dir
file mkdir $constr_dir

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
    Top_Wrapper.v
}

foreach f $design_files {
    set in_file [file join $src_dir $f]
    set out_file [file join $gen_src_dir $f]
    if {![file exists $in_file]} {
        error "Missing source file: $in_file"
    }
    set fh [open $in_file r]
    set data [read $fh]
    close $fh

    if {$f eq "FP.v"} {
        set data [string map [list \
            "D:/Git/Repository/Neural_Network/shinFPGA/mem/w1.mem" [to_forward_slash [file join $mem_dir w1.mem]] \
            "D:/Git/Repository/Neural_Network/shinFPGA/mem/w2.mem" [to_forward_slash [file join $mem_dir w2.mem]] \
            "D:/Git/Repository/Neural_Network/shinFPGA/mem/b1.mem" [to_forward_slash [file join $mem_dir b1.mem]] \
            "D:/Git/Repository/Neural_Network/shinFPGA/mem/b2.mem" [to_forward_slash [file join $mem_dir b2.mem]] \
        ] $data]
    }

    set fh [open $out_file w]
    puts -nonewline $fh $data
    close $fh
}

set xdc_file [file join $constr_dir shinfpga_vcu118_jtagclk.xdc]
set fh [open $xdc_file w]
puts $fh {# VCU118 / XCVU9P JTAG programming validation constraints}
puts $fh {create_clock -period 3.333 -name sys_clk_p [get_ports clk_p]}
puts $fh {}
puts $fh {set_property PACKAGE_PIN G31 [get_ports clk_p]}
puts $fh {set_property PACKAGE_PIN F31 [get_ports clk_n]}
puts $fh {set_property IOSTANDARD DIFF_SSTL12 [get_ports clk_p]}
puts $fh {set_property IOSTANDARD DIFF_SSTL12 [get_ports clk_n]}
puts $fh {}
puts $fh {set_property PACKAGE_PIN L19 [get_ports reset]}
puts $fh {set_property IOSTANDARD LVCMOS12 [get_ports reset]}
puts $fh {set_property CLOCK_DEDICATED_ROUTE FALSE [get_nets -of_objects [get_ports reset]]}
puts $fh {}
puts $fh {set_property PACKAGE_PIN AT32 [get_ports {tx_result_led[0]}]}
puts $fh {set_property PACKAGE_PIN AV34 [get_ports {tx_result_led[1]}]}
puts $fh {set_property PACKAGE_PIN AY30 [get_ports {tx_result_led[2]}]}
puts $fh {set_property PACKAGE_PIN BB32 [get_ports {tx_result_led[3]}]}
puts $fh {set_property PACKAGE_PIN BF32 [get_ports {tx_result_led[4]}]}
puts $fh {set_property PACKAGE_PIN AU37 [get_ports {tx_result_led[5]}]}
puts $fh {set_property PACKAGE_PIN AV39 [get_ports {tx_result_led[6]}]}
puts $fh {set_property PACKAGE_PIN AW40 [get_ports {tx_result_led[7]}]}
puts $fh {set_property IOSTANDARD LVCMOS12 [get_ports {tx_result_led[*]}]}
puts $fh {}
puts $fh {create_pblock pblock_core}
puts $fh {add_cells_to_pblock [get_pblocks pblock_core] -top}
puts $fh {resize_pblock [get_pblocks pblock_core] -add {SLR1}}
puts $fh {}
puts $fh {set_property BITSTREAM.STARTUP.DONE_CYCLE 4 [current_design]}
puts $fh {set_property BITSTREAM.STARTUP.GTS_CYCLE 5 [current_design]}
puts $fh {set_property BITSTREAM.STARTUP.GWE_CYCLE 6 [current_design]}
puts $fh {set_property BITSTREAM.STARTUP.LCK_CYCLE NoWait [current_design]}
puts $fh {set_property BITSTREAM.STARTUP.MATCH_CYCLE Auto [current_design]}
puts $fh {set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]}
close $fh

create_project -force $project_name $project_dir -part $part_name
set_property target_language Verilog [current_project]
set_property default_lib xil_defaultlib [current_project]

add_files -fileset sources_1 [glob -nocomplain [file join $gen_src_dir *.v]]
if {![file exists $ip_xci]} {
    error "Missing clock wizard XCI: $ip_xci"
}
add_files -fileset sources_1 $ip_xci
add_files -fileset constrs_1 $xdc_file

set_property top Top_Wrapper [current_fileset]
update_compile_order -fileset sources_1

upgrade_ip [get_ips clk_wiz_0] -quiet
generate_target all [get_ips clk_wiz_0]
export_ip_user_files -of_objects [get_ips clk_wiz_0] -no_script -sync -force -quiet

puts "PROJECT_CREATED=[file join $project_dir ${project_name}.xpr]"
puts "LOCAL_SOURCES=$gen_src_dir"
puts "CONSTRAINTS=$xdc_file"
