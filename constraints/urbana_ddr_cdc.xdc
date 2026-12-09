# Calibration is consumed as a static status bit through two audio-domain stages.
set_false_path -to [get_pins -hier -filter {NAME =~ *ddr_calib_meta_reg/D}]
