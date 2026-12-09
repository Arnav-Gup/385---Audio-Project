# Refresh the platform AND imported firmware after the final matching XSA export.
set root [file normalize [file join [file dirname [info script]] ..]]
set hardware [file join $root build voicelab_debug.xsa]
if {[llength $argv] > 0} {set hardware [file normalize [lindex $argv 0]]}
set workspace [file join $root vitis_workspace]
if {[file tail $hardware] eq "voicelab_live.xsa"} {
    set workspace [file join $root vitis_workspace_live]
}
if {[file tail $hardware] eq "voicelab_ddr.xsa"} {set workspace [file join $root vitis_workspace_ddr]}
if {[llength $argv] > 1} {set workspace [file normalize [lindex $argv 1]]}
setws $workspace
platform active voicelab_platform
platform config -updatehw $hardware
platform generate
foreach source [glob [file join $root firmware *.c] [file join $root firmware *.h]] {
    file copy -force $source [file join $workspace voicelab_app src [file tail $source]]
}
app build -name voicelab_app
set stem [file rootname [file tail $hardware]]
file copy -force [file join $workspace voicelab_app Debug voicelab_app.elf] [file join [file dirname $hardware] ${stem}.elf]
puts "Refreshed BSP and current firmware against $hardware."
