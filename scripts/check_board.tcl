# Read-only JTAG inventory. Does not program or reset hardware.
open_hw_manager
connect_hw_server -url localhost:3121
set targets [get_hw_targets -quiet]
puts "VOICELAB_JTAG_TARGETS: $targets"
foreach target $targets {
    current_hw_target $target
    open_hw_target
    puts "VOICELAB_JTAG_DEVICES: [get_hw_devices]"
    close_hw_target
}
disconnect_hw_server
close_hw_manager
