# xsct scripts/program_live.tcl [hw_server_url]
# Programs volatile FPGA configuration and runs the matching firmware.
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build live]
set bit [file join $out voicelab_live.bit]
set xsa [file join $out voicelab_live.xsa]
set elf [file join $out voicelab_live.elf]
foreach artifact [list $bit $xsa $elf] {
    if {![file isfile $artifact]} {error "Missing live build artifact: $artifact"}
}
set server tcp:127.0.0.1:3121
if {[llength $argv] > 0} {set server [lindex $argv 0]}
connect -url $server
targets -set -filter {name =~ "xc7s50*"}
fpga -file $bit
after 1000
configparams mdm-detect-bscan-mask 2
targets -set -nocase -filter {name =~ "*microblaze*#0" && bscan == "USER2"}
loadhw -hw $xsa -regs
rst -system
after 3000
targets -set -nocase -filter {name =~ "*microblaze*#0" && bscan == "USER2"}
dow $elf
con
puts "VoiceLab live firmware running. UART 115200 8N1; press E to enable."
