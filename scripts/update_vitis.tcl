# Refresh the existing Vitis platform after the final matching debug XSA export.
set root [file normalize [file join [file dirname [info script]] ..]]
setws [file join $root vitis_workspace]
platform active voicelab_platform
platform config -updatehw [file join $root build voicelab_debug.xsa]
platform generate
app build -name voicelab_app
file copy -force [file join $root vitis_workspace voicelab_app Debug voicelab_app.elf] [file join $root build voicelab_debug.elf]
puts "Refreshed BSP/application against the final VoiceLab debug XSA."
