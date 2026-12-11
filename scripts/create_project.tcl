# Run: vivado -mode batch -source scripts/create_project.tcl
# New project, new BD; imports only the Lab 7 BD as a starting template.
set root [file normalize [file join [file dirname [info script]] ..]]
set ref [file join $root reference 385_lab7_2]
set labip [file join $ref ip_repo hdmi_text_controller_1_0]
set target debug
if {[llength $argv] > 0} {set target [lindex $argv 0]}
if {$target ni {debug live ddr}} {error "Use -tclargs debug, live, or ddr"}
set project_dir [file join $root [dict get {debug vivado live vivado_live ddr vivado_ddr} $target]]
if {[llength $argv] > 1} {set project_dir [file normalize [lindex $argv 1]]}
create_project voicelab $project_dir -part xc7s50csga324-1 -force
set_property target_language Verilog [current_project]
set_property ip_repo_paths [list [file join $ref ip_repo]] [current_project]
update_ip_catalog
add_files [glob [file join $root rtl *.sv]]
add_files [file join $root rtl voicelab_module.v]
if {$target eq "ddr"} {
    set_property verilog_define {VOICELAB_DDR3=1} [current_fileset]
    add_files [file join $root rtl ddr_clip_axi.v]
}
add_files [file join $labip src font_rom.sv]
import_ip -files [file join $labip src clk_wiz_0 clk_wiz_0.xci]
import_ip -files [file join $labip src hdmi_tx_0 hdmi_tx_0.xci]
# This wizard is driven by an INTERNAL buffered AXI clock, not an FPGA input pin.
set_property CONFIG.PRIM_SOURCE No_buffer [get_ips clk_wiz_0]
generate_target all [get_ips clk_wiz_0]
file mkdir [file join $root build]
# Rename JSON BD design rather than modifying the user's reference project.
set handle [open [file join $ref lab7_2_block.srcs sources_1 bd mb_graphics mb_graphics.bd] r]
set bd_text [read $handle]
close $handle
set bd_text [string map {mb_graphics voicelab_bd lab7_2_block.gen voicelab.gen} $bd_text]
set bd_dir [file join $project_dir voicelab.srcs sources_1 bd voicelab_bd]
file mkdir $bd_dir
set bd_copy [file join $bd_dir voicelab_bd.bd]
set handle [open $bd_copy w]; puts $handle $bd_text; close $handle
read_bd $bd_copy
open_bd_design $bd_copy
delete_bd_objs [get_bd_intf_ports HDMI_0]
delete_bd_objs [get_bd_cells hdmi_text_controller_0]
update_compile_order -fileset sources_1
create_bd_cell -type module -reference voicelab_module voicelab_0
# Only the debug build substitutes synthetic samples.
set_property CONFIG.DEBUG_SYNTHETIC [expr {$target eq "debug"}] [get_bd_cells voicelab_0]
set_property CONFIG.CLIP_SECONDS_DISPLAY [expr {$target eq "ddr"}] [get_bd_cells voicelab_0]
connect_bd_intf_net [get_bd_intf_pins microblaze_0_axi_periph/M02_AXI] [get_bd_intf_pins voicelab_0/S_AXI]
connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins voicelab_0/S_AXI_ACLK]
connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_aresetn] [get_bd_pins voicelab_0/S_AXI_ARESETN]
foreach name {pcm_in pcm_out pcm_in_valid pcm_out_valid busy deadline_misses enable mute clean_enable compress_enable noise_inject_enable lms_cancel_enable reverb_enable mode volume playback_speed coeff_we coeff_addr coeff_data clip_slot clip_record_toggle clip_play_command clip_delete_command clip_occupied clip_recording clip_playing clip_library_full clip_active_slot clip_sample_count clip_duration_hundredths clip_durations hdmi_clk_n hdmi_clk_p hdmi_tx_n hdmi_tx_p} {
    make_bd_pins_external [get_bd_pins voicelab_0/$name]
    set external [get_bd_ports ${name}_0]
    set_property name $name $external
}
set p [create_bd_port -dir O -type clk audio_clk]
set_property CONFIG.FREQ_HZ 100000000 $p
connect_bd_net $p [get_bd_pins clk_wiz_1/clk_out1]
set p [create_bd_port -dir O -type rst audio_resetn]
set_property CONFIG.POLARITY ACTIVE_LOW $p
connect_bd_net $p [get_bd_pins rst_clk_wiz_1_100M/peripheral_aresetn]
# Reuse the verified existing HDMI peripheral address, now vacated in the NEW BD.
assign_bd_address -offset 0x44A00000 -range 4K -target_address_space [get_bd_addr_spaces microblaze_0/Data] [get_bd_addr_segs -of_objects [get_bd_intf_pins voicelab_0/S_AXI]] -force
if {$target ne "debug"} {
    # CPU-controlled mode-0 SPI to the Urbana MAX3421E, independent of audio.
    set_property CONFIG.NUM_MI 4 [get_bd_cells microblaze_0_axi_periph]
    set usb_gpio [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 usb_host_gpio]
    set_property -dict [list CONFIG.C_IS_DUAL 1 CONFIG.C_GPIO_WIDTH 3 CONFIG.C_GPIO2_WIDTH 1 \
        CONFIG.C_ALL_OUTPUTS 1 CONFIG.C_ALL_INPUTS_2 1 CONFIG.C_DOUT_DEFAULT 0x00000004] $usb_gpio
    connect_bd_intf_net [get_bd_intf_pins microblaze_0_axi_periph/M03_AXI] [get_bd_intf_pins usb_host_gpio/S_AXI]
    connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins usb_host_gpio/s_axi_aclk] [get_bd_pins microblaze_0_axi_periph/M03_ACLK]
    connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_aresetn] [get_bd_pins usb_host_gpio/s_axi_aresetn] [get_bd_pins microblaze_0_axi_periph/M03_ARESETN]
    connect_bd_net [create_bd_port -dir O -from 2 -to 0 usb_spi_out] [get_bd_pins usb_host_gpio/gpio_io_o]
    connect_bd_net [create_bd_port -dir I -from 0 -to 0 usb_spi_miso] [get_bd_pins usb_host_gpio/gpio2_io_i]
    assign_bd_address -offset 0x40000000 -range 64K -target_address_space [get_bd_addr_spaces microblaze_0/Data] [get_bd_addr_segs -of_objects [get_bd_intf_pins usb_host_gpio/S_AXI]] -force
}
if {$target eq "ddr"} {source [file join $root scripts add_urbana_ddr.tcl]}
validate_bd_design
save_bd_design
generate_target all [get_files $bd_copy]
set wrapper [make_wrapper -files [get_files $bd_copy] -top]
add_files -norecurse $wrapper
add_files -fileset constrs_1 [file join $root constraints voicelab_debug.xdc]
set_property USED_IN_SYNTHESIS false [get_files voicelab_debug.xdc]
if {$target ne "debug"} {
    add_files -fileset constrs_1 [file join $root constraints urbana_audio_template.xdc]
    set_property USED_IN_SYNTHESIS false [get_files urbana_audio_template.xdc]
    add_files -fileset constrs_1 [file join $root constraints urbana_usb_host.xdc]
    set_property USED_IN_SYNTHESIS false [get_files urbana_usb_host.xdc]
    set_property top voicelab_live_top [current_fileset]
} else {
    set_property top voicelab_debug_top [current_fileset]
}
if {$target eq "ddr"} {
    add_files -fileset constrs_1 [file join $root constraints urbana_ddr_cdc.xdc]
    set_property USED_IN_SYNTHESIS false [get_files urbana_ddr_cdc.xdc]
}
update_compile_order -fileset sources_1
write_bd_tcl -force [file join $root build voicelab_${target}_bd.tcl]
puts "VOICE LAB PROJECT CREATED: [get_property DIRECTORY [current_project]]"
