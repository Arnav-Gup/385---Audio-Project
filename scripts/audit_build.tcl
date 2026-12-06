set root [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $root vivado voicelab.xpr]
open_run impl_1
set pipeline [get_cells -hier -quiet -filter {NAME =~ *wr_en_q_reg*}]
if {![llength $pipeline]} {error "Final implementation does not contain the expected RAM write pipeline"}
if {[llength [get_cells -hier -quiet -filter {NAME =~ *wr_allow*}]]} {error "Stale reset gate implementation"}
puts "AUDIT PASS: RAM write pipeline present: $pipeline"
report_clocks -file [file join $root build debug_clocks.rpt]
report_drc -file [file join $root build debug_drc.rpt]
