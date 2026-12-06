# Live target only. Urbana V2I1 microphone and PWM pins.
# https://www.realdigital.org/downloads/1f07b1146ec59e165634a5b6c782a17d.txt
set_property -dict {PACKAGE_PIN E12 IOSTANDARD LVCMOS33} [get_ports {MIC_CLK}]
set_property -dict {PACKAGE_PIN D12 IOSTANDARD LVCMOS33} [get_ports {MIC_DATA}]
set_property -dict {PACKAGE_PIN B13 IOSTANDARD LVCMOS33} [get_ports {SPKL}]
set_property -dict {PACKAGE_PIN B14 IOSTANDARD LVCMOS33} [get_ports {SPKR}]

# The PDM pin terminates at the input synchronizer's first stage.
set_false_path -from [get_ports MIC_DATA]
