# Re-run post-route physical optimization for the DDR live design and export
# the timing-checked BIT/XSA pair. Use after scripts/build_live.tcl has routed
# the DDR project. Example:
#   vivado -mode batch -source scripts/physopt_routed_ddr.tcl -tclargs <project-dir> <output-dir>
# This does not rebuild synthesis or routing; it opens impl_1's routed design.

if {[llength $argv] < 1 || [llength $argv] > 2} {
    error "Usage: physopt_routed_ddr.tcl <project-dir> ?<output-dir>?"
}
set project_dir [file normalize [lindex $argv 0]]
set out [expr {[llength $argv] > 1 ? [file normalize [lindex $argv 1]] : [file join $project_dir build ddr]}]
set xpr [file join $project_dir voicelab.xpr]
if {![file exists $xpr]} { error "Vivado project not found: $xpr" }
file mkdir $out
open_project $xpr
if {[get_property TOP [get_filesets sources_1]] ne "voicelab_live_top"} {
    error "Expected voicelab_live_top in the live DDR project"
}
set defines [get_property VERILOG_DEFINE [get_filesets sources_1]]
if {[lsearch -glob $defines VOICELAB_DDR3*] < 0} {
    error "The project is not configured for the DDR3 clip target"
}
set run_status [get_property STATUS [get_runs impl_1]]
if {![string match "*Complete*" $run_status]} {
    error "impl_1 is not complete; route the project first (status: $run_status)"
}
open_run impl_1
set preopt [file join $out voicelab_ddr_preopt_routed.dcp]
write_checkpoint -force $preopt
report_timing_summary -report_unconstrained -file [file join $out timing_before_physopt.rpt]

# Vivado 2022.2 selects post-route physical optimization automatically when
# the currently open design is routed. Do not pass the unsupported -post_route.
phys_opt_design -directive AggressiveExplore
report_timing_summary -report_unconstrained -file [file join $out timing.rpt]
report_utilization -file [file join $out utilization.rpt]
report_utilization -hierarchical -file [file join $out utilization_hierarchical.rpt]
report_cdc -details -file [file join $out cdc.rpt]
report_drc -file [file join $out drc.rpt]
report_bus_skew -warn_on_violation -file [file join $out bus_skew.rpt]

foreach delay_type {max min} {
    set worst [get_timing_paths -delay_type $delay_type -max_paths 1]
    if {![llength $worst] || [get_property SLACK $worst] < 0} {
        error "Post-route DDR design has missing or negative $delay_type slack"
    }
}
write_checkpoint -force [file join $out voicelab_ddr_physopt.dcp]
set bit [file join $out voicelab_ddr.bit]
write_bitstream -force $bit
write_hw_platform -fixed -include_bit -force -file [file join $out voicelab_ddr.xsa]
if {![file exists $bit] || ![file exists [file join $out voicelab_ddr.xsa]]} {
    error "Post-route BIT/XSA export did not produce both artifacts"
}
puts "PASS: optimized routed DDR BIT/XSA export has nonnegative setup and hold slack"
