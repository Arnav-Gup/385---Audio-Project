# One-time migration of the initial generated project to VoiceLab's pin-only XDC.
set root [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $root vivado voicelab.xpr]
foreach old [get_files -quiet *VGA_controller.sv] {remove_files $old}
if {![llength [get_files -quiet *video_timing.sv]]} {add_files [file join $root rtl video_timing.sv]}
foreach old [get_files -quiet *mb_usb_hdmi_top.xdc] {remove_files $old}
if {![llength [get_files -quiet *voicelab_debug.xdc]]} {
    add_files -fileset constrs_1 [file join $root constraints voicelab_debug.xdc]
}
set_property USED_IN_SYNTHESIS false [get_files voicelab_debug.xdc]
set_property CONFIG.PRIM_SOURCE No_buffer [get_ips clk_wiz_0]
generate_target all [get_ips clk_wiz_0]
open_bd_design [get_files *voicelab_bd.bd]
update_compile_order -fileset sources_1
puts [update_module_reference -verbose [get_ips voicelab_bd_voicelab_0_0]]
validate_bd_design
save_bd_design
generate_target all [get_files *voicelab_bd.bd]
update_compile_order -fileset sources_1
reset_runs synth_1
close_project
source [file join $root scripts build_debug.tcl]
