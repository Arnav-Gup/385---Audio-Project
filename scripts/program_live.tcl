# xsct scripts/program_live.tcl [hw_server_url]
# Programs volatile FPGA configuration and runs the matching firmware.
set root [file normalize [file join [file dirname [info script]] ..]]
set out [file join $root build live]
set server tcp:127.0.0.1:3121
if {[llength $argv] > 0} {set server [lindex $argv 0]}
connect -url $server
targets -set -filter {name =~ "xc7s50*"}
fpga -file [file join $out voicelab_live.bit]
after 1000
targets -set -filter {name =~ "MicroBlaze*"}
rst -processor
dow [file join $out voicelab_live.elf]
con
puts "VoiceLab live firmware running. UART 115200 8N1; press E to enable."
