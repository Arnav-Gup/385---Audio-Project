set root [file normalize [file join [file dirname [info script]] ..]]
set target debug
if {[llength $argv]} {set target [lindex $argv 0]}
if {$target ni {debug live}} {error "Use -tclargs debug or live"}
if {$target eq "live"} {
    open_project [file join $root vivado_live voicelab.xpr]
    set output [file join $root build live voicelab_live.xsa]
    file mkdir [file dirname $output]
} else {
    open_project [file join $root vivado voicelab.xpr]
    set output [file join $root build voicelab_control.xsa]
}
# Hardware description only, for BSP compilation while implementation runs.
write_hw_platform -fixed -force -file $output
puts "BSP-only hardware export; build_live.tcl replaces the live XSA with its implemented bitstream."
