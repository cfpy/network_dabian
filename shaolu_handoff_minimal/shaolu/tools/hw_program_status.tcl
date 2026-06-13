set bit_file [lindex $argv 0]
if {$bit_file eq ""} {
    error "Usage: vivado -mode batch -source tools/hw_program_status.tcl -tclargs <bit_file>"
}

puts "BIT_FILE=$bit_file"

open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target

set devs [get_hw_devices]
puts "HW_DEVICES=$devs"
foreach dev $devs {
    puts "DEVICE=$dev"
    foreach prop {PART IDCODE REGISTER.IR.BITS PROGRAM.FILE STATUS} {
        if {![catch {get_property $prop $dev} val]} {
            puts "  $prop=$val"
        }
    }
}

set candidates [get_hw_devices *xcvu9p*]
if {[llength $candidates] == 0} {
    error "No xcvu9p device found. Devices seen: $devs"
}

set dev [lindex $candidates 0]
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
set_property PROGRAM.FILE $bit_file $dev

puts "PROGRAMMING_DEVICE=$dev"
if {[catch {program_hw_devices $dev} err opts]} {
    puts "PROGRAM_FAILED=$err"
    puts "PROGRAM_ERROR_INFO=[dict get $opts -errorinfo]"
} else {
    puts "PROGRAM_OK"
}

refresh_hw_device -update_hw_probes false $dev
puts "POST_PROGRAM_PROPERTIES"
foreach prop {PART IDCODE STATUS REGISTER.CONFIG_STATUS REGISTER.BOOT_STATUS REGISTER.IR.BITS} {
    if {![catch {get_property $prop $dev} val]} {
        puts "  $prop=$val"
    }
}
