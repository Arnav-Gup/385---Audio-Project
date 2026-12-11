# Generate the live project first with create_project.tcl -tclargs live.
set root [file normalize [file join [file dirname [info script]] ..]]
set project_dir [file join $root vivado_live]
if {[llength $argv]} {set project_dir [file normalize [lindex $argv 0]]}
set output_dir ""
if {[llength $argv] > 1} {set output_dir [file normalize [lindex $argv 1]]}
set jobs 4
open_project [file join $project_dir voicelab.xpr]
if {[get_property TOP [get_filesets sources_1]] ne "voicelab_live_top"} {
    error "This project does not have the live audio top"
}
launch_runs synth_1 -jobs $jobs
wait_on_run synth_1
if {![string match "*Complete*" [get_property STATUS [get_runs synth_1]]]} {
    error "Live synthesis failed"
}
launch_runs impl_1 -to_step write_bitstream -jobs $jobs
wait_on_run impl_1
if {![string match "*Complete*" [get_property STATUS [get_runs impl_1]]]} {
    error "Live implementation failed"
}
open_run impl_1
set ddr [expr {[lsearch -glob [get_property VERILOG_DEFINE [get_filesets sources_1]] VOICELAB_DDR3*] >= 0}]
set out [expr {$output_dir eq "" ? [file join $root build [expr {$ddr ? "ddr" : "live"}]] : $output_dir}]
set stem [expr {$ddr ? "voicelab_ddr" : "voicelab_live"}]
file mkdir $out
report_timing_summary -report_unconstrained -file [file join $out timing.rpt]
report_utilization -file [file join $out utilization.rpt]
report_cdc -details -file [file join $out cdc.rpt]
report_drc -file [file join $out drc.rpt]
foreach delay_type {max min} {
    set worst [get_timing_paths -delay_type $delay_type -max_paths 1]
    if {![llength $worst] || [get_property SLACK $worst] < 0} {
        error "Live build has missing or negative $delay_type timing slack"
    }
}
write_hw_platform -fixed -include_bit -force -file [file join $out ${stem}.xsa]
file copy -force [file join $project_dir voicelab.runs impl_1 voicelab_live_top.bit] [file join $out ${stem}.bit]
puts "PASS: live audio implementation and hardware export"
