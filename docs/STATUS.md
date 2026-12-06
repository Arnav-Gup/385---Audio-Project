# VoiceLab progress - December 5, 2026

Latest user update: Krishna has completed the FIR on his own machine and will supply the files later. This supersedes the handoff's earlier reported implementation status, but is not local compilation/verification of his FIR.

## Implemented and checked

- Read the handoff and all three supplied PDFs, including diagram/image pages; inspected Lab 7 top, BD, AXI RTL, font, timing generator, XDC, IP and saved reports.
- Created a separate Vivado 2022.2 project and new VoiceLab BD for xc7s50csga324-1. BD validation and output generation pass.
- Implemented audio_axi/audio_regs, audio_level, waveform_buffer, waveform_renderer, ui_renderer, graphics_top and supporting CDC/reset modules. Kept independent audio valid pulses and no graphics backpressure.
- Implemented C driver, safe disabled/idle coefficient loading, low/high-pass presets, UART controls and USB boot-keyboard report adapter.
- Generated the actual Vitis platform/BSP from `build/voicelab_control.xsa`, and compiled/linked `vitis_workspace/voicelab_app/Debug/voicelab_app.elf`. Copy: `build/voicelab_debug.elf`.
- BSP confirms 100 MHz CPU, XPAR_VOICELAB_0_BASEADDR=0x44A00000, high address 0x44A00FFF, UART 0x40600000. Application uses generated macros.
- Firmware size: text 8104, data 320, bss 3104 bytes, total 11528 bytes, within 32 KiB local memory. See `build/firmware_size.txt`.

## Verification evidence

| Check | Result | Evidence |
|---|---|---|
| AXI reset/readback, AW/W skew, WSTRB, B/R stalls, unsafe/RO/reserved writes, coefficient endpoints/negative bits, partial-transaction reset | PASS | build/tests/tb_audio_axi.log |
| Peak: zero, signs, -32768, last sample, valid gaps/window restart | PASS | build/tests/tb_audio_level.log |
| Snapshot: asynchronous clocks, valid gaps, 256-sample fill, missing ACK, display stability through next-bank fill, bank alternation, reset/restart | PASS | build/tests/tb_waveform_buffer.log |
| Fast pixel clock: snapshot publication waits for final pipelined RAM write | PASS | build/tests/tb_waveform_fast.log |
| Graphics: full frame, independent tap valids, signed sample positions, BRAM/pixel/timing alignment, blanking, title/debug-label checks | PASS | build/tests/tb_graphics.log |
| Timing generator: complete 800x525 frame, 307200 visible pixels, sync intervals and counter wrap | PASS | build/tests/tb_video_timing.log |
| Rendered RTL frame visual inspection | PASS | build/graphics_preview.png |
| Host C driver, coefficient safety/bit patterns, volume clamps, USB held-key/rollover behavior, busy timeout | PASS | build/firmware_test.log |
| Vitis 2022.2 application compile/link against actual BSP | PASS | build/create_vitis.log and ELF |
| Final netlist contains both tested registered RAM write controls, with no stale reset gate | PASS | build/audit_build.log |

Simulation does not model analog microphone/PWM behavior or metastability. CDC protocol tests establish logical bank ownership, not physical implementation timing sign-off.

## Build status

The VoiceLab peripheral out-of-context synthesis passes with zero errors/critical warnings. Its latest report confirms **2 RAMB18E1** waveform memories, 859 LUTs, 637 registers, no latches and 1 DSP (synthetic gain). This excludes the processor and clock/HDMI IP black boxes; it is not whole-design utilization.

The final **synthetic debug** build completed synthesis, placement, routing and bitstream generation in Vivado 2022.2. The new project fixes the duplicate primary clock, pixel-wizard input-buffer setting and asynchronous RAM controls found during integration. Video counters use synchronous resets; RAM write address/data/enable are staged together and the snapshot is published only after the last write commits.

| Final debug metric | Result |
|---|---|
| Setup WNS / TNS | +0.808 ns / 0 ns |
| Hold WHS / THS | +0.009 ns / 0 ns |
| Unconstrained internal endpoints / registers without clocks | 0 / 0 |
| CDC detailed report | 12 informational synchronized crossings, 0 warnings, 0 critical findings |
| LUTs / flip-flops / latches | 2505 / 2069 / 0 |
| Block RAM | 8 RAMB36 + 2 RAMB18 (waveforms), 9 tiles total |
| DSP / MMCM | 4 / 2 |
| Default routed DRC | 0 errors; 2 DPIP-1 synthetic DSP-input pipelining advisories |

Evidence: `build/final_build.log`, `build/debug_timing.rpt`, `build/debug_utilization.rpt`, `build/debug_cdc.rpt`, and `vivado/voicelab.runs/impl_1/voicelab_debug_top_drc_routed.rpt`.

**Timing limits:** setup/hold results apply to constrained paths. The timing report still lists 2 inputs and 5 outputs without external delay budgets. Methodology retains vendor MicroBlaze/MDM/HDMI asynchronous-reset advisories, a generic TIMING-9 advisory, and reset/UART external-delay advisories; the detailed CDC report has no warnings/critical findings. These have not been suppressed or represented as a complete external-interface/board sign-off. The reused BRAM's 50 MHz out-of-context clock-target warning also remains; the full routed design is timed at the actual 100 MHz system clock.

Final matching outputs are `build/voicelab_debug.bit`, `build/voicelab_debug.xsa` (includes bitstream), and `build/voicelab_debug.elf`. Vitis platform/BSP/application were refreshed from the final XSA using `scripts/update_vitis.tcl`; see `build/update_vitis.log`. Firmware remains 11528 bytes total. These are for synthetic HDMI/UART board bring-up only, not live voice or FIR validation.

`scripts/package_workspace.py` checks that the XSA's embedded bitstream matches the saved BIT, that Vitis used the final XSA, and that imported firmware sources match the editable source tree. `build/manifest.json` records source/artifact SHA-256 hashes. The source/debug ZIP includes the reused IP/template files needed for recreation, but omits generated Vivado/Vitis workspaces and old Lab 7 build runs; regenerate those workspaces using the scripts in README.

## Still required for the live baseline

1. Krishna's actual FIR/audio I/O/pipeline files and matching coefficient/configuration contract. The current synthetic source is only for independent control/graphics debugging; its mode 1 is attenuation, not a FIR implementation.
2. A joint board top connecting Krishna's audio modules. The official microphone/PWM pin map is now provided in `constraints/urbana_audio_template.xdc`, kept out of the synthetic debug build; its reference names must match the eventual top. No audio pins have been guessed.
3. Actual USB host hardware/library. The supplied Lab 7 archive has UART/HDMI/MicroBlaze but no USB host or Vitis application. The USB report adapter does not enumerate a device by itself.
4. Set DEBUG_SYNTHETIC=0, connect the real audio taps/status/control, regenerate hardware export/BSP/ELF and perform timing/CDC checks again.
5. Physical board tests: startup/reset, USB/UART, HDMI, low-level tone, mic bypass, FIR, preset changes and continuous deadline monitoring. No physical board test or audible result is claimed.
6. Freeze matching known-good bitstream/XSA/ELF only after actual live-audio validation. Current artifacts are an Arnav control/graphics bring-up milestone, not `baseline-v1`.

See `INTERFACE_CONTRACT.md` and `FOR_KRISHNA.md` for the integration boundary and exact remaining decisions.
