set root [file normalize [file join [file dirname [info script]] ..]]
open_project [file join $root vivado voicelab.xpr]
# Hardware description only, for BSP compilation while implementation runs.
write_hw_platform -fixed -force -file [file join $root build voicelab_control.xsa]
