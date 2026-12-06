# VoiceLab board pins reused from supplied Lab 7 XDC.
# The BD clock wizard defines the 100 MHz primary clock; do not duplicate it.
# Mic/PWM pins are deliberately absent until verified for real audio integration.
# Configuration bank values verified against Real Digital's Urbana constraints:
# https://www.realdigital.org/downloads/1f07b1146ec59e165634a5b6c782a17d.txt
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property -dict {PACKAGE_PIN N15 IOSTANDARD LVCMOS33} [get_ports {Clk}]

# Reset button
set_property -dict {PACKAGE_PIN J2 IOSTANDARD LVCMOS25} \
    [get_ports {reset_rtl_0}]

# UART
set_property -dict {PACKAGE_PIN B16 IOSTANDARD LVCMOS33} \
    [get_ports {uart_rtl_0_rxd}]

set_property -dict {PACKAGE_PIN A16 IOSTANDARD LVCMOS33} \
    [get_ports {uart_rtl_0_txd}]

# HDMI differential clock
set_property -dict {PACKAGE_PIN V17 IOSTANDARD TMDS_33} \
    [get_ports {hdmi_tmds_clk_n}]

set_property -dict {PACKAGE_PIN U16 IOSTANDARD TMDS_33} \
    [get_ports {hdmi_tmds_clk_p}]

# HDMI differential data: channel 0
set_property -dict {PACKAGE_PIN U18 IOSTANDARD TMDS_33} \
    [get_ports {hdmi_tmds_data_n[0]}]

set_property -dict {PACKAGE_PIN U17 IOSTANDARD TMDS_33} \
    [get_ports {hdmi_tmds_data_p[0]}]

# HDMI differential data: channel 1
set_property -dict {PACKAGE_PIN R17 IOSTANDARD TMDS_33} \
    [get_ports {hdmi_tmds_data_n[1]}]

set_property -dict {PACKAGE_PIN R16 IOSTANDARD TMDS_33} \
    [get_ports {hdmi_tmds_data_p[1]}]

# HDMI differential data: channel 2
set_property -dict {PACKAGE_PIN T14 IOSTANDARD TMDS_33} \
    [get_ports {hdmi_tmds_data_n[2]}]

set_property -dict {PACKAGE_PIN R14 IOSTANDARD TMDS_33} \
    [get_ports {hdmi_tmds_data_p[2]}]
