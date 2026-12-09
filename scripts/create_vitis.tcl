# xsct scripts/create_vitis.tcl
set root [file normalize [file join [file dirname [info script]] ..]]
set workspace [file join $root vitis_workspace]

set hardware [file join $root build voicelab_debug.xsa]
if {[llength $argv] > 0} {set hardware [file normalize [lindex $argv 0]]}
if {[file tail $hardware] eq "voicelab_live.xsa"} {
    set workspace [file join $root vitis_workspace_live]
}
if {[file tail $hardware] eq "voicelab_ddr.xsa"} {set workspace [file join $root vitis_workspace_ddr]}
if {[llength $argv] > 1} {set workspace [file normalize [lindex $argv 1]]}
setws $workspace
platform create -name voicelab_platform -hw $hardware
domain create -name standalone_domain -os standalone -proc microblaze_0
bsp config stdin axi_uartlite_0
bsp config stdout axi_uartlite_0
platform generate
app create -name voicelab_app -platform voicelab_platform -domain standalone_domain -template {Empty Application(C)}
importsources -name voicelab_app -path [file join $root firmware]
app build -name voicelab_app
set output [file dirname $hardware]
set stem [file rootname [file tail $hardware]]
file copy -force [file join $workspace voicelab_app Debug voicelab_app.elf] [file join $output ${stem}.elf]
puts "Firmware built against the generated VoiceLab hardware platform."
