# Real Digital Urbana V2I1 schematic and ECE 385 Urbana constraints.
set_property -dict {PACKAGE_PIN N15 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -name sys_clk -period 10.000 [get_ports clk]

set_property -dict {PACKAGE_PIN J2 IOSTANDARD LVCMOS25} [get_ports reset_btn]
set_property -dict {PACKAGE_PIN G1 IOSTANDARD LVCMOS25} [get_ports fir_switch]
set_property -dict {PACKAGE_PIN D12 IOSTANDARD LVCMOS33} [get_ports mic_data]
set_property -dict {PACKAGE_PIN E12 IOSTANDARD LVCMOS33} [get_ports mic_clk]
set_property -dict {PACKAGE_PIN B13 IOSTANDARD LVCMOS33 SLEW SLOW} [get_ports audio_left]
set_property -dict {PACKAGE_PIN B14 IOSTANDARD LVCMOS33 SLEW SLOW} [get_ports audio_right]

# These three ports terminate at the first stage of a synchronizer.
# The synchronizer stages and the capture strobe stay timed by sys_clk.
set_false_path -from [get_ports {reset_btn fir_switch mic_data}]

set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
