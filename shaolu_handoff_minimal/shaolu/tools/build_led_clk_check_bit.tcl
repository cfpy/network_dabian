set root_dir [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file normalize [file join $root_dir fixed_shinFPGA_ledcheck_project]]
set project_name "fixed_shinFPGA_ledcheck"
set part_name "xcvu9p-flga2104-2L-e"

if {[file exists $project_dir]} {
    set expected_parent [file normalize $root_dir]
    set actual_parent [file normalize [file dirname $project_dir]]
    if {$actual_parent ne $expected_parent || [file tail $project_dir] ne "fixed_shinFPGA_ledcheck_project"} {
        error "Refusing to clean unexpected project directory: $project_dir"
    }
    file delete -force $project_dir
}

file mkdir $project_dir
file mkdir [file join $project_dir src]

set rtl_file [file join $project_dir src led_clk_check.v]
set fh [open $rtl_file w]
puts $fh {module led_clk_check(}
puts $fh {    input  wire clk_p,}
puts $fh {    input  wire clk_n,}
puts $fh {    input  wire reset,}
puts $fh {    output wire [7:0] tx_result_led}
puts $fh {);}
puts $fh {    wire clk_300m_raw;}
puts $fh {    wire clk_100m_stable;}
puts $fh {    wire locked;}
puts $fh {}
puts $fh {    IBUFDS #(.DIFF_TERM("FALSE"), .IBUF_LOW_PWR("TRUE"), .IOSTANDARD("LVDS"))}
puts $fh {    u_ibufds (.I(clk_p), .IB(clk_n), .O(clk_300m_raw));}
puts $fh {}
puts $fh {    clk_wiz_0 u_clk_wiz (}
puts $fh {        .clk_in1(clk_300m_raw),}
puts $fh {        .clk_out1(clk_100m_stable),}
puts $fh {        .reset(1'b0),}
puts $fh {        .locked(locked)}
puts $fh {    );}
puts $fh {}
puts $fh {    reg reset_meta = 1'b1;}
puts $fh {    reg reset_sync = 1'b1;}
puts $fh {    always @(posedge clk_100m_stable) begin}
puts $fh {        reset_meta <= reset | ~locked;}
puts $fh {        reset_sync <= reset_meta;}
puts $fh {    end}
puts $fh {}
puts $fh {    reg [31:0] count = 32'd0;}
puts $fh {    always @(posedge clk_100m_stable) begin}
puts $fh {        if (reset_sync) begin}
puts $fh {            count <= 32'd0;}
puts $fh {        end else begin}
puts $fh {            count <= count + 1'b1;}
puts $fh {        end}
puts $fh {    end}
puts $fh {}
puts $fh {    assign tx_result_led[0] = count[22];}
puts $fh {    assign tx_result_led[1] = count[23];}
puts $fh {    assign tx_result_led[2] = count[24];}
puts $fh {    assign tx_result_led[3] = count[25];}
puts $fh {    assign tx_result_led[4] = count[26];}
puts $fh {    assign tx_result_led[5] = count[27];}
puts $fh {    assign tx_result_led[6] = locked;}
puts $fh {    assign tx_result_led[7] = count[26];}
puts $fh {endmodule}
close $fh

set xdc_file [file join $project_dir led_clk_check.xdc]
set fh [open $xdc_file w]
puts $fh {create_clock -period 3.333 -name sys_clk_p [get_ports clk_p]}
puts $fh {}
puts $fh {set_property PACKAGE_PIN G31 [get_ports clk_p]}
puts $fh {set_property PACKAGE_PIN F31 [get_ports clk_n]}
puts $fh {set_property IOSTANDARD LVDS [get_ports clk_p]}
puts $fh {set_property IOSTANDARD LVDS [get_ports clk_n]}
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
puts $fh {set_property PACKAGE_PIN AV36 [get_ports {tx_result_led[6]}]}
puts $fh {set_property PACKAGE_PIN BA37 [get_ports {tx_result_led[7]}]}
puts $fh {set_property IOSTANDARD LVCMOS12 [get_ports {tx_result_led[*]}]}
puts $fh {}
puts $fh {set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]}
close $fh

create_project -force $project_name $project_dir -part $part_name
set_property target_language Verilog [current_project]
set_property default_lib xil_defaultlib [current_project]
add_files -fileset sources_1 $rtl_file
set_property top led_clk_check [current_fileset]

create_ip -name clk_wiz -vendor xilinx.com -library ip -version 6.0 -module_name clk_wiz_0
set clk_ip [get_ips clk_wiz_0]
set_property -dict [list \
    CONFIG.PRIM_IN_FREQ {300.000} \
    CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {100.000} \
    CONFIG.USE_LOCKED {true} \
    CONFIG.USE_RESET {true} \
    CONFIG.RESET_TYPE {ACTIVE_HIGH} \
    CONFIG.PRIMITIVE {MMCM} \
] $clk_ip
generate_target all $clk_ip
export_ip_user_files -of_objects $clk_ip -no_script -sync -force -quiet

add_files -fileset constrs_1 $xdc_file
update_compile_order -fileset sources_1

launch_runs synth_1 -jobs 8
wait_on_run synth_1
set synth_status [get_property STATUS [get_runs synth_1]]
puts "SYNTH_STATUS=$synth_status"
if {![string match "*Complete*" $synth_status]} {
    error "Synthesis did not complete: $synth_status"
}

launch_runs impl_1 -to_step write_bitstream -jobs 8
wait_on_run impl_1
set impl_status [get_property STATUS [get_runs impl_1]]
puts "IMPL_STATUS=$impl_status"
if {![string match "*Complete*" $impl_status]} {
    error "Implementation/bitstream did not complete: $impl_status"
}

set bit_file [file normalize [file join $project_dir ${project_name}.runs impl_1 led_clk_check.bit]]
set out_bit [file normalize [file join $root_dir fixed shinFPGA led_clk_check.bit]]
file copy -force $bit_file $out_bit
puts "BIT_FILE=$bit_file"
puts "COPIED_BIT_FILE=$out_bit"
