set root [file normalize [file join [file dirname [info script]] ..]]
set target debug
if {[llength $argv]} {set target [lindex $argv 0]}
if {$target ni {debug live ddr}} {error "Use -tclargs debug, live, or ddr"}
set project_dir [dict get {debug vivado live vivado_live ddr vivado_ddr} $target]
if {[llength $argv] > 1} {set project_dir [file normalize [lindex $argv 1]]}
set output_dir ""
if {[llength $argv] > 2} {set output_dir [file normalize [lindex $argv 2]]}
set out [expr {$output_dir ne "" ? $output_dir : ($target eq "debug" ? [file join $root build] : [file join $root build $target])}]
set prefix [expr {$target eq "debug" ? "debug_" : ""}]
open_project [file join $root $project_dir voicelab.xpr]
open_run impl_1
set pipeline [get_cells -hier -quiet -filter {NAME =~ *wr_en_q_reg*}]
if {![llength $pipeline]} {error "Final implementation does not contain the expected RAM write pipeline"}
if {[llength [get_cells -hier -quiet -filter {NAME =~ *wr_allow*}]]} {error "Stale reset gate implementation"}
puts "AUDIT PASS: RAM write pipeline present: $pipeline"
if {[llength [get_cells -hier -quiet -filter {IS_BLACKBOX == 1}]]} {error "Unresolved implementation black box"}
if {$target ne "debug"} {
    set dsp [get_cells -hier -quiet -filter {REF_NAME == DSP48E1 && NAME =~ *audio_i*}]
    if {[llength $dsp] < 4} {error "Expected the real four-PE audio FIR in the live implementation"}
    set array_dsp [get_cells -hier -quiet -filter {REF_NAME == DSP48E1 && NAME =~ *audio_i*fir*mac*array_i*}]
    if {[llength $array_dsp] != 4} {error "Expected exactly four DSP48E1 cells in the shared systolic array; found [llength $array_dsp]"}
    puts "AUDIT PASS: shared FIR/LMS systolic-array DSP48E1 cells: [llength $array_dsp]"
    if {$target eq "ddr"} {
        set lms_weights [get_cells -hier -quiet -filter {NAME =~ *audio_i*fir*g_lms*weights_reg*}]
        if {![llength $lms_weights]} {error "DDR LMS registers were not preserved in the routed design"}
        puts "AUDIT PASS: LMS adaptive-weight registers present: [llength $lms_weights]"
    }
    set wave_bram [get_cells -hier -quiet -filter {REF_NAME == RAMB18E1 && NAME =~ *voicelab*}]
    if {[llength $wave_bram] < 2} {error "Expected both waveform BRAMs in the live implementation"}
    puts "AUDIT PASS: live audio DSP cells: [llength $dsp]"
    puts "AUDIT PASS: waveform RAMB18 cells: [llength $wave_bram]"
    set echo_bram [get_cells -hier -quiet -filter {REF_NAME == RAMB36E1 && NAME =~ *audio_i*echo*}]
    set expected_echo_bram [expr {$target eq "ddr" ? 8 : 2}]
    if {[llength $echo_bram] != $expected_echo_bram} {
        error "Expected $expected_echo_bram Echo RAMB36 cells for this sample-rate target; found [llength $echo_bram]"
    }
    puts "AUDIT PASS: Echo delay RAMB36 cells: [llength $echo_bram] (expected $expected_echo_bram) ($echo_bram)"
}
if {$target eq "ddr"} {
    if {[llength [get_ports -quiet ddr3_addr*]] != 13 ||
        ![llength [get_cells -hier -quiet -filter {NAME =~ *ddr_calib_sync_reg}]]} {
        error "Expected Urbana DDR3 address pins and synchronized calibration status"
    }
    puts "AUDIT PASS: Urbana DDR3 pins and calibration status present"
}
report_clocks -file [file join $out ${prefix}clocks.rpt]
report_drc -file [file join $out ${prefix}drc.rpt]
