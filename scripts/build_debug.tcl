set root [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $root vivado voicelab.xpr]
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {error "Synthesis failed"}
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {error "Implementation failed"}
open_run impl_1
report_timing_summary -report_unconstrained -file [file join $root build debug_timing.rpt]
report_utilization -file [file join $root build debug_utilization.rpt]
report_cdc -details -file [file join $root build debug_cdc.rpt]
foreach delay_type {max min} {
    set worst [get_timing_paths -delay_type $delay_type -max_paths 1]
    if {[llength $worst] && [get_property SLACK $worst] < 0} {
        error "Negative $delay_type timing slack; inspect debug_timing.rpt before using this build"
    }
}
write_hw_platform -fixed -include_bit -force -file [file join $root build voicelab_debug.xsa]
file copy -force [file join $root vivado voicelab.runs impl_1 voicelab_debug_top.bit] [file join $root build voicelab_debug.bit]
puts "SYNTHETIC DEBUG BUILD ONLY - no live audio subsystem included"
