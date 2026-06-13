set root_dir [file normalize [file join [file dirname [info script]] ..]]
set out_dir [file normalize [file join $root_dir shinFPGA_startup_check]]
set part_name "xcvu9p_CIV-flga2104-1-i"

proc write_heartbeat_rtl {rtl_file} {
    set fh [open $rtl_file w]
    puts $fh {`timescale 1ns / 1ps}
    puts $fh {}
    puts $fh {module Top_Wrapper(}
    puts $fh {    input  wire clk_p,}
    puts $fh {    input  wire clk_n,}
    puts $fh {    input  wire reset,}
    puts $fh {    output wire [7:0] tx_result_led}
    puts $fh {);}
    puts $fh {    wire clk_300m_raw;}
    puts $fh {    IBUFDS ibufds_inst (}
    puts $fh {        .O(clk_300m_raw),}
    puts $fh {        .I(clk_p),}
    puts $fh {        .IB(clk_n)}
    puts $fh {    );}
    puts $fh {}
    puts $fh {    reg [31:0] heartbeat_cnt = 32'd0;}
    puts $fh {    always @(posedge clk_300m_raw or posedge reset) begin}
    puts $fh {        if (reset)}
    puts $fh {            heartbeat_cnt <= 32'd0;}
    puts $fh {        else}
    puts $fh {            heartbeat_cnt <= heartbeat_cnt + 1'b1;}
    puts $fh {    end}
    puts $fh {}
    puts $fh {    assign tx_result_led = {heartbeat_cnt[31:25], 1'b1};}
    puts $fh {endmodule}
    close $fh
}

proc write_xdc {xdc_file startup_clk} {
    set fh [open $xdc_file w]
    puts $fh {create_clock -period 3.333 -name sys_clk_p [get_ports clk_p]}
    puts $fh {}
    puts $fh {set_property PACKAGE_PIN G31 [get_ports clk_p]}
    puts $fh {set_property PACKAGE_PIN F31 [get_ports clk_n]}
    puts $fh {set_property IOSTANDARD DIFF_SSTL12 [get_ports clk_p]}
    puts $fh {set_property IOSTANDARD DIFF_SSTL12 [get_ports clk_n]}
    puts $fh {}
    puts $fh {set_property PACKAGE_PIN L19 [get_ports reset]}
    puts $fh {set_property IOSTANDARD LVCMOS12 [get_ports reset]}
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
    puts $fh "set_property BITSTREAM.STARTUP.STARTUPCLK $startup_clk \[current_design\]"
    puts $fh {set_property BITSTREAM.STARTUP.LCK_CYCLE NoWait [current_design]}
    puts $fh {set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]}
    close $fh
}

proc build_one {startup_clk out_dir part_name} {
    set run_dir [file normalize [file join $out_dir $startup_clk]]
    set project_name "startup_${startup_clk}"
    set project_dir [file join $run_dir $project_name]
    file mkdir $run_dir

    set rtl_file [file join $run_dir heartbeat_top.v]
    set xdc_file [file join $run_dir startup_${startup_clk}.xdc]
    write_heartbeat_rtl $rtl_file
    write_xdc $xdc_file $startup_clk

    create_project -force $project_name $project_dir -part $part_name
    set_property target_language Verilog [current_project]
    add_files -fileset sources_1 $rtl_file
    add_files -fileset constrs_1 $xdc_file
    set_property top Top_Wrapper [current_fileset]
    update_compile_order -fileset sources_1

    launch_runs synth_1 -jobs 8
    wait_on_run synth_1
    set synth_status [get_property STATUS [get_runs synth_1]]
    puts "SYNTH_STATUS_$startup_clk=$synth_status"
    if {![string match "*Complete*" $synth_status]} {
        error "Synthesis failed for $startup_clk: $synth_status"
    }

    launch_runs impl_1 -to_step write_bitstream -jobs 8
    wait_on_run impl_1
    set impl_status [get_property STATUS [get_runs impl_1]]
    puts "IMPL_STATUS_$startup_clk=$impl_status"
    if {![string match "*Complete*" $impl_status]} {
        error "Implementation failed for $startup_clk: $impl_status"
    }

    open_run impl_1
    puts "READBACK_STARTUPCLK_$startup_clk=[get_property BITSTREAM.STARTUP.STARTUPCLK [current_design]]"
    puts "READBACK_LCK_CYCLE_$startup_clk=[get_property BITSTREAM.STARTUP.LCK_CYCLE [current_design]]"
    puts "READBACK_COMPRESS_$startup_clk=[get_property BITSTREAM.GENERAL.COMPRESS [current_design]]"
    close_project

    set bit_file [file normalize [file join $project_dir ${project_name}.runs impl_1 Top_Wrapper.bit]]
    file copy -force $bit_file [file join $run_dir Top_Wrapper_${startup_clk}.bit]
    puts "BIT_$startup_clk=[file join $run_dir Top_Wrapper_${startup_clk}.bit]"
}

file mkdir $out_dir
build_one Cclk $out_dir $part_name
build_one JtagClk $out_dir $part_name

puts "OUTPUT_DIR=$out_dir"
