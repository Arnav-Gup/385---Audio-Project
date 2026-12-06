# VoiceLab - Arnav baseline workspace

## For Krishna: clone and integrate

This repository contains Arnav's control/graphics sources and synthetic debug artifacts. Krishna's FIR/audio subsystem has not yet been added. The debug FIR selection only attenuates synthetic PCM.

```powershell
git clone https://github.com/Arnav-Gup/385---Audio-Project.git
cd 385---Audio-Project
```

Start with [the interface contract](docs/INTERFACE_CONTRACT.md), [the short partner handoff](docs/FOR_KRISHNA.md), and [verified status](docs/STATUS.md). To integrate into your audio project, reuse the modules under `rtl/` and `firmware/` while preserving your FIR/audio implementation. Check the actual clock/reset and disabled/idle coefficient-loading behavior before connecting the boundary.

Generated Vivado/Vitis workspaces are not stored in Git. Run the recreation commands below with your local Vivado/Vitis 2022.2 executable paths, then open `vivado/voicelab.xpr`. The required Lab 7 reference IP and BD template are included. Matching prebuilt debug BIT/XSA/ELF files and reports are under `build/`; these are synthetic HDMI/UART bring-up artifacts, not board-verified live-audio results.

New project created for Vivado/Vitis **2022.2**, Urbana **xc7s50csga324-1**. Lab 7 is reference material. The original ZIP and source PDFs are unchanged.

Open `vivado/voicelab.xpr`. The default top is `voicelab_debug_top`, a synthetic HDMI/UART bring-up build. It intentionally has no live microphone, Krishna FIR or analog audio output. See `docs/INTERFACE_CONTRACT.md` before live integration.

If using `VoiceLab_Arnav_Source_and_Debug.zip`, first extract it and run the recreation steps below. The archive contains sources, required reference IP/template files and debug artifacts; generated Vivado/Vitis workspaces are kept in the existing local folder and can be regenerated from the archive.

## What is here

| Directory | Contents |
|---|---|
| rtl | Modular AXI/register control, peak detector, dual-clock waveform snapshots, renderer/UI, reset/metadata bridges, peripheral and debug shell |
| constraints | VoiceLab pin-only XDC derived from Lab 7; primary clock is defined once by the BD clock wizard |
| firmware | C driver, safe coefficient programming, low/high-pass presets, UART application, USB boot-keyboard report adapter |
| tests | Self-checking AXI, signed peak, asynchronous snapshot and graphics simulations; C driver/input tests |
| scripts | New Vivado project generation, debug bitstream build, RTL tests, Vitis platform/application generation |
| docs | Supplied handoff copy, extracted document context, integration contract and progress/limitations |
| reference | Extracted Lab 7 archive; reused course clock/timing/font/HDMI/processor infrastructure |
| build | Simulation logs, renderer preview and generated build reports/artifacts |

## Reproduce in dependency order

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

Program the generated debug bitstream and matching firmware ELF, connect HDMI and a UART terminal at 115200 8N1. Firmware starts disabled/muted. **E** enables, **D** disables, **1/2** selects normal/FIR, **+/-** changes volume, **M** mutes, **L/H** loads moving-average/high-pass presets, **S** prints status. In this debug build the FIR label is a control exercise and output is simply attenuated synthetic PCM. No headphones test is possible with this build.

`usb_input.c` handles report decoding and key edges only. No USB host controller, hardware ports or USB driver were in the supplied archive. Connect the actual Lab 7 USB host stack to `usb_input_report()` when supplied; until then UART provides working application controls. The USB requirement is still pending board integration.

## Engineering notes

Waveform snapshots use 2 banks per channel, 256 signed samples per bank. The renderer owns one bank for the full visible frame. Audio may discard visualization samples while awaiting bank release, but actual audio has no graphics backpressure. BRAM data and x/y/sync/de all have one matching pixel-cycle latency. Magnitude handles -32768 and includes the last valid sample in each peak window.

The BRAM write controls/data are registered together; snapshot publication waits for the final staged write to commit. This accepts the first valid sample after reset and also handles a pixel clock faster than the audio clock. Memory contents are never bulk-reset; invalid snapshots remain hidden until completely filled.

`video_timing.sv` adapts the course's 800x525/640x480 timing with synchronous counter resets, avoiding asynchronous RAM address changes. Sync/de describe the current coordinates. The imported pixel clock wizard uses `No_buffer` because its input is the internal BD-generated clock. The board clock wizard owns the only primary-clock definition.

AXI and audio share the actual BD-generated clock. Configuration, coefficient pulses, busy and deadline counters cannot be connected directly to an unrelated clock domain. See the contract for the disabled/idle coefficient policy and register map. Baseline supports bypass/FIR only; particles, robot, echo, DDR3 and SD are deferred.

The PDFs contain plans, illustrative code and older deadlines/maps. The supplied `VoiceLab_Baseline_AI_Handoff.md` is the current project specification; explicit user instructions establish Arnav as the "partner" and require a new workspace. Only Krishna's two MAC modules were reported tested in that handoff. Arnav subsequently reported that Krishna has completed the FIR on his machine and will provide its files later; those sources have not yet been inspected here. Nothing in this workspace certifies live audio or board functionality before hardware tests.

Reused course material retains its original attribution in `reference`. New RTL/C/Tcl and tests were generated with Codex assistance and reviewed through the included checks; record this assistance in the course report according to course policy. `docs/STATUS.md` records actual validation and remaining work.
