# Real Digital Urbana constraints V2I1, USB host SPI and active-low reset.
# https://www.realdigital.org/downloads/1f07b1146ec59e165634a5b6c782a17d.txt
set_property -dict {PACKAGE_PIN U12 IOSTANDARD LVCMOS33} [get_ports USB_SPI_MISO]
set_property -dict {PACKAGE_PIN V15 IOSTANDARD LVCMOS33} [get_ports USB_SPI_MOSI]
set_property -dict {PACKAGE_PIN V14 IOSTANDARD LVCMOS33} [get_ports USB_SPI_CCLK]
set_property -dict {PACKAGE_PIN T12 IOSTANDARD LVCMOS33} [get_ports USB_SS_B]
set_property -dict {PACKAGE_PIN V13 IOSTANDARD LVCMOS33} [get_ports USB_RESET_B]
set_false_path -from [get_ports USB_SPI_MISO] -to [get_cells -hier -filter {NAME =~ *usb_miso_meta_reg}]
