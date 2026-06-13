set xpr [lindex $argv 0]
if {$xpr eq ""} {
    error "Usage: vivado -mode batch -source tools/report_bitstream_properties.tcl -tclargs <project.xpr>"
}

open_project $xpr
open_run impl_1

puts "PROJECT=[current_project]"
puts "PART=[get_property PART [current_project]]"
puts "CURRENT_DESIGN=[current_design]"

set props [lsort [list_property [current_design]]]
puts "MATCHING_PROPERTIES_BEGIN"
foreach p $props {
    if {[string match -nocase "*BITSTREAM*" $p] || [string match -nocase "*START*" $p] || [string match -nocase "*CONFIG*" $p] || [string match -nocase "*CYCLE*" $p]} {
        if {[catch {get_property $p [current_design]} v]} {
            set v "<unreadable>"
        }
        puts "$p=$v"
    }
}
puts "MATCHING_PROPERTIES_END"
