# VoiceLab

The [DDR3 clip target](docs/DDR_CLIPS.md) extends the three-slot library
to two-minute clips at 40 kHz.

## Live audio baseline

For the full build/program procedure and acceptance checks, see
[Integrated live bring-up](docs/LIVE_BRINGUP.md). To build everything on
this machine, run `./scripts/build_all_live.ps1` from the repository root.

`voicelab_live_top` connects the Urbana microphone, two-stage PDM decimator,
folded 16-tap FIR, and fractional PWM output to the shared MicroBlaze/AXI
clock domain. The HDMI dashboard shows side-by-side waveforms from microphone PCM and
the selected, volume-adjusted PCM sent to PWM. FIR, Robot, and Echo highlights
can be combined; it also shows clip rate, playback state, peak levels, volume,
and side-by-side waveforms.
The optional Clean stage is controlled with **C** and starts off; it
conditions live or replayed PCM before effect selection while leaving
recorded clips and the input waveform raw.
Use the Urbana USB-A host port for a wired USB HID boot keyboard or use
the programming USB port's UART at 115200 8N1. The separate synthetic
debug project remains available.
The DDR clip target additionally exposes reset-off **N** demo-noise and **A**
LMS-cancellation controls for a deterministic cancellation A/B; the 16 kHz
target does not advertise these controls.

Build the live target with Vivado/Vitis 2022.2 for the Urbana
`xc7s50csga324-1`. Run these commands from the repository root, substituting
your tool installation paths:

```powershell
& ./scripts/run_tests.ps1 -VivadoBin 'C:/Xilinx/Vivado/2022.2/bin'
& 'C:/Xilinx/Vivado/2022.2/bin/vivado.bat' -mode batch -source scripts/create_project.tcl -tclargs live
& 'C:/Xilinx/Vivado/2022.2/bin/vivado.bat' -mode batch -source scripts/build_live.tcl
# For the DDR target, after route, run post-route timing recovery and export:
& 'C:/Xilinx/Vivado/2022.2/bin/vivado.bat' -mode batch -source scripts/physopt_routed_ddr.tcl -tclargs vivado_ddr build/ddr
& 'C:/Xilinx/Vitis/2022.2/bin/xsct.bat' scripts/create_vitis.tcl build/live/voicelab_live.xsa
```

The live project is `vivado_live/voicelab.xpr`. Use the matching BIT/XSA
under `build/live/`; the matching ELF is copied there as well as remaining
under `vitis_workspace_live/voicelab_app/Debug/`.
Use USB keyboard, UART, and HDMI to check FIR, Robot, Echo, stacked effects,
Clean A/B, clip-speed changes, volume, presets, mute, and deadline status.
Keys 2/6/7 toggle FIR/Robot/Echo independently. **T** toggles Schroeder
reverb after those effects. Key 1 clears the effect mask and Clean/LMS/
compression/reverb. Brackets change saved-clip speed from 0.50x to 2.00x in 0.25x
steps using sample repeat/skip; live audio remains at its normal cadence. Clip
replay returns to live audio at the recorded length.
The Echo effect repeats one sample 4,000 samples later at half amplitude
(250 ms at 16 kHz); record at least a quiet quarter-second tail if you want to
hear the repeat before live microphone audio resumes. The FPGA audio path has separate digital
FIR response checks for a 1 kHz tone and DC. Physical acceptance of the new
keyboard and HDMI dashboard is pending. The standalone `urbana_audio_top.sv` and
`constraints/urbana_audio.xdc` are for audio-only bring-up and are not the
joint live top or its constraint set.

See the [interface contract](docs/INTERFACE_CONTRACT.md) and
[verification status](docs/STATUS.md) before freezing a board build.
## What is here

| Directory | Contents |
|---|---|
| rtl | Modular AXI/register control, peak detector, dual-clock waveform snapshots, renderer/UI, reset/metadata bridges, peripheral and debug shell |
| constraints | VoiceLab pin-only XDC derived from Lab 7; primary clock is defined once by the BD clock wizard |
| firmware | C driver, safe coefficient programming, low/high-pass presets, UART controls, MAX3421E host driver and USB boot keyboard controls |
| tests | Self-checking AXI, signed peak, waveform and graphics simulations, FIR response checks, and C tests for the driver and USB host |
| scripts | New Vivado project generation, debug bitstream build, RTL tests, Vitis platform/application generation |
| docs | Supplied handoff copy, extracted document context, integration contract and progress/limitations |
| reference | Extracted Lab 7 archive; reused course clock/timing/font/HDMI/processor infrastructure |
| build | Simulation logs, renderer preview and generated build reports/artifacts |

## Reproduce the synthetic debug build

From this folder in PowerShell:

```powershell
& 'D:\Vivado\2022.2\bin\vivado.bat' -mode batch -source scripts/create_project.tcl
& .\scripts\run_tests.ps1
gcc -std=c11 -Wall -Wextra -Werror -Itests -Ifirmware firmware/audio_driver.c firmware/ui.c firmware/usb_input.c tests/test_firmware.c -o build/test_firmware.exe
& .\build\test_firmware.exe
& 'D:\Vivado\2022.2\bin\vivado.bat' -mode batch -source scripts/build_debug.tcl
& 'D:\Vitis\2022.2\bin\xsct.bat' scripts/create_vitis.tcl
```

`create_project.tcl` recreates the generated Vivado project; keep custom edits in source/Tcl or save a backup first. `create_vitis.tcl` is for a new Vitis workspace; use Vitis rebuild for subsequent updates. The firmware is built from copied sources in Vitis; reimport modified files when changing the originals.

For an existing Vitis workspace after a new hardware export, run `xsct scripts/update_vitis.tcl` to update the platform/BSP and rebuild the application against the final XSA.

Program the generated debug bitstream and matching firmware ELF, connect HDMI and a UART terminal at 115200 8N1. Firmware starts disabled/muted. **E** enables, **D** disables, **1** clears effects/Clean/LMS/compression/reverb, **2/6/7** toggle FIR/Robot/Echo, **T** toggles reverb, **[ / ]** change clip rate, **+/-** changes volume, **M** mutes, **L/H** loads moving-average/high-pass presets, **S** prints status. In this debug build the effect buttons exercise the shared control/display interface and output is synthetic PCM; use the live target for audio effect acceptance. No headphones test is possible with this build.

The live target includes the MAX3421E USB path. The synthetic debug target
uses UART controls.

## Engineering notes

Waveform snapshots use 2 banks per channel, 256 signed samples per bank. The renderer owns one bank for the full visible frame. Audio may discard visualization samples while awaiting bank release, but actual audio has no graphics backpressure. BRAM data and x/y/sync/de all have one matching pixel-cycle latency. Magnitude handles -32768 and includes the last valid sample in each peak window.

The BRAM write controls/data are registered together; snapshot publication waits for the final staged write to commit. This accepts the first valid sample after reset and also handles a pixel clock faster than the audio clock. Memory contents are never bulk-reset; invalid snapshots remain hidden until completely filled.

`video_timing.sv` adapts the course's 800x525/640x480 timing with synchronous counter resets, avoiding asynchronous RAM address changes. Sync/de describe the current coordinates. The imported pixel clock wizard uses `No_buffer` because its input is the internal BD-generated clock. The board clock wizard owns the only primary-clock definition.

AXI and audio share the actual BD-generated clock. Configuration, coefficient pulses, busy and deadline counters cannot be connected directly to an unrelated clock domain. See the contract for the disabled/idle coefficient policy and register map. Robot/Echo are optional post-baseline modes. DDR3 clip recording/playback is implemented as a separate 40 kHz target; Urbana calibration and audio acceptance remain pending. SD remains deferred.

The PDFs contain plans, illustrative code and older deadlines/maps. The supplied `VoiceLab_Baseline_AI_Handoff.md` is the current project specification; explicit user instructions establish Arnav as the "partner" and require a new workspace. Use the verification status for current results.

Reused course material retains its original attribution in `reference`. New RTL/C/Tcl and tests were generated with Codex assistance and reviewed through the included checks; record this assistance in the course report according to course policy. `docs/STATUS.md` records actual validation and remaining work.
