# INTEGRATION REFERENCE ONLY: not added to the synthetic debug project's fileset.
# Official Urbana constraints V2I1, accessed December 5, 2026:
# https://www.realdigital.org/downloads/1f07b1146ec59e165634a5b6c782a17d.txt
# These names match the official reference. Adapt to the final JOINT top's
# actual ports once Krishna's microphone/PWM modules are supplied.
set_property -dict {PACKAGE_PIN E12 IOSTANDARD LVCMOS33} [get_ports {MIC_CLK}]
set_property -dict {PACKAGE_PIN D12 IOSTANDARD LVCMOS33} [get_ports {MIC_DATA}]
set_property -dict {PACKAGE_PIN B13 IOSTANDARD LVCMOS33} [get_ports {SPKL}]
set_property -dict {PACKAGE_PIN B14 IOSTANDARD LVCMOS33} [get_ports {SPKR}]
