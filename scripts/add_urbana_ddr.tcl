# Source from create_project.tcl with the live block design open.
# Board-specific MIG settings from Real Digital's UrbanaDDRtest.tcl.
set clocks [get_bd_cells clk_wiz_1]
set_property -dict [list CONFIG.NUM_OUT_CLKS 3 CONFIG.CLKOUT2_USED true \
    CONFIG.CLKOUT2_REQUESTED_OUT_FREQ 200.000 CONFIG.CLKOUT3_USED true \
    CONFIG.CLKOUT3_REQUESTED_OUT_FREQ 333.333] $clocks

set mig [create_bd_cell -type ip -vlnv xilinx.com:ip:mig_7series:4.2 clip_mig]
set component [get_property CONFIG.Component_Name $mig]
set mig_dir [get_property IP_DIR [get_ips $component]]
file mkdir $mig_dir
set f [open [file join $root reference urbana_ddr3 urbana_ddr3.prj] r]
set xml [read $f]
close $f
set f [open [file join $mig_dir mig_a.prj] w]
puts -nonewline $f [string map [list bd_mig_7series_0_0 $component] $xml]
close $f
set_property -dict [list CONFIG.BOARD_MIG_PARAM Custom CONFIG.MIG_DONT_TOUCH_PARAM Custom \
    CONFIG.RESET_BOARD_INTERFACE Custom CONFIG.XML_INPUT_FILE mig_a.prj] $mig
connect_bd_intf_net [create_bd_intf_port -mode Master \
    -vlnv xilinx.com:interface:ddrx_rtl:1.0 ddr3] [get_bd_intf_pins clip_mig/DDR3]

set bridge [create_bd_cell -type module -reference ddr_clip_axi clip_transport]
set smart [create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 clip_interconnect]
set_property -dict [list CONFIG.NUM_SI 1 CONFIG.NUM_MI 1 CONFIG.NUM_CLKS 2] $smart
set ui_reset [create_bd_cell -type ip -vlnv xilinx.com:ip:proc_sys_reset:5.0 clip_ui_reset]
connect_bd_intf_net [get_bd_intf_pins clip_transport/M_AXI] [get_bd_intf_pins clip_interconnect/S00_AXI]
connect_bd_intf_net [get_bd_intf_pins clip_interconnect/M00_AXI] [get_bd_intf_pins clip_mig/S_AXI]
connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins clip_interconnect/aclk] [get_bd_pins clip_transport/aclk]
connect_bd_net [get_bd_pins clk_wiz_1/clk_out2] [get_bd_pins clip_mig/clk_ref_i]
connect_bd_net [get_bd_pins clk_wiz_1/clk_out3] [get_bd_pins clip_mig/sys_clk_i]
connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_reset] [get_bd_pins clip_mig/sys_rst]
connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_aresetn] \
    [get_bd_pins clip_interconnect/aresetn] [get_bd_pins clip_transport/aresetn]
connect_bd_net [get_bd_pins clip_mig/ui_clk] [get_bd_pins clip_interconnect/aclk1] [get_bd_pins clip_ui_reset/slowest_sync_clk]
connect_bd_net [get_bd_pins clip_mig/ui_clk_sync_rst] [get_bd_pins clip_ui_reset/ext_reset_in]
connect_bd_net [get_bd_pins clip_mig/mmcm_locked] [get_bd_pins clip_ui_reset/dcm_locked]
connect_bd_net [get_bd_pins clip_ui_reset/peripheral_aresetn] [get_bd_pins clip_mig/aresetn]
connect_bd_net [create_bd_port -dir O ddr_calibrated] [get_bd_pins clip_mig/init_calib_complete]
foreach name {request_valid request_write request_address request_data request_ready response_valid response_error response_data} {
    make_bd_pins_external [get_bd_pins clip_transport/$name]
    set_property name $name [get_bd_ports ${name}_0]
}
set clip_space [get_bd_addr_spaces -of_objects [get_bd_intf_pins clip_transport/M_AXI]]
assign_bd_address -offset 0 -range 128M -target_address_space $clip_space \
    [get_bd_addr_segs clip_mig/memmap/memaddr] -force
