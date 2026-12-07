set root [file normalize [file join [file dirname [info script]] ..]]
set target debug
if {[llength $argv]} {set target [lindex $argv 0]}
if {$target ni {debug live}} {error "Use -tclargs debug or live"}
set project_dir [expr {$target eq "live" ? "vivado_live" : "vivado"}]
if {[llength $argv] > 1} {set project_dir [file normalize [lindex $argv 1]]}
set out [expr {$target eq "live" ? [file join $root build live] : [file join $root build]}]
set prefix [expr {$target eq "live" ? "" : "debug_"}]
open_project [file join $root $project_dir voicelab.xpr]
open_run impl_1
set pipeline [get_cells -hier -quiet -filter {NAME =~ *wr_en_q_reg*}]
if {![llength $pipeline]} {error "Final implementation does not contain the expected RAM write pipeline"}
if {[llength [get_cells -hier -quiet -filter {NAME =~ *wr_allow*}]]} {error "Stale reset gate implementation"}
puts "AUDIT PASS: RAM write pipeline present: $pipeline"
if {[llength [get_cells -hier -quiet -filter {IS_BLACKBOX == 1}]]} {error "Unresolved implementation black box"}
if {$target eq "live"} {
    set dsp [get_cells -hier -quiet -filter {REF_NAME == DSP48E1 && NAME =~ *audio_i*}]
    if {[llength $dsp] < 4} {error "Expected the real four-PE audio FIR in the live implementation"}
    set wave_bram [get_cells -hier -quiet -filter {REF_NAME == RAMB18E1 && NAME =~ *voicelab*}]
    if {[llength $wave_bram] < 2} {error "Expected both waveform BRAMs in the live implementation"}
    puts "AUDIT PASS: live audio DSP cells: [llength $dsp]"
    puts "AUDIT PASS: waveform RAMB18 cells: [llength $wave_bram]"
}
report_clocks -file [file join $out ${prefix}clocks.rpt]
report_drc -file [file join $out ${prefix}drc.rpt]
