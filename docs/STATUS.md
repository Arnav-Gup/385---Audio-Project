# VoiceLab progress

## DDR3 clip target

The DDR3 target is based on Krishna's clip-library and Clean updates. It
stores three clips of up to 120 seconds each at 40 kHz using 16-bit PCM.
The 16 kHz BRAM target is still available. Implementation met timing
with +0.128 ns setup slack and +0.011 ns hold slack, both with zero
failing endpoints. All 23 RTL test files and both C host tests passed.
The tests include DDR clip boundaries and write errors, independent AXI
write channel handshakes, and a 2,500-cycle PCM sample interval.

The CDC report recognizes the two-flop audio-domain calibration status
synchronizer. The remaining reports include SmartConnect vendor FIFO data
warnings, a MIG reset synchronizer warning, and a critical CDC-10 finding
where the MIG combines system reset, delay-control readiness and clock
lock before its internal reset synchronizer. DRC reports no errors and
two warnings for the MIG PLL clock buffering and the audio gain DSP.
These findings are recorded without suppressing their report entries.

Physical DDR calibration and audio recording/playback are pending. The
final local JTAG scan found no connected board.
See [DDR3 build and board check](DDR_CLIPS.md).

## Combined Urbana baseline

The live build includes the tested two-stage microphone decimator and
fractional headphone PWM, the programmable systolic FIR, and the
MicroBlaze-controlled HDMI dashboard and USB keyboard host.

- Vivado 2022.2 routed the combined design with 1.368 ns setup slack,
  0.030 ns hold slack, and zero failing endpoints.
- All 16 RTL benches passed. The system bench compared 330 PCM results
  and checked both rendered traces. The firmware and USB host C tests passed.
- Vitis 2022.2 built the application from the implemented hardware export.
  The package check verified the BIT, XSA, ELF, and firmware sources.
- The combined baseline was reported working on the Urbana on December 8,
  2026.

## Clip recording and playback feature

The live design now adds three independent volatile clip slots. Each slot can
hold up to four seconds of 16 kHz mono audio (64,000 samples). Samples are
stored as 8-bit G.711 μ-law to fit the library in on-chip BRAM; playback
reconstructs signed 16-bit PCM before the existing FIR/gain/PWM path. The
library captures live microphone PCM regardless of mute or effect selection.
Recording selects the next free slot and never overwrites an occupied slot.
The HDMI screen shows slot occupancy/duration, active selection, input/output
waveforms, peak rings, playback/recording state, and control hints.

- All 19 RTL benches passed. Clip-specific tests cover three-slot isolation,
  deletion, overwrite protection, exact 4.00-second capacity, repeated replay
  through the real FIR/PWM path, and zero sample-deadline misses.
- Vivado 2022.2 implementation and bitstream generation passed. Routed timing
  is +1.084 ns setup and +0.013 ns hold, with zero failing endpoints. DRC has
  zero errors. Utilization is 5,272 LUTs, 5,504 registers, 57 BRAM tiles, and
  9 DSPs.
- Physical board acceptance of the new clip controls, storage, replay and HDMI
  screen is pending. Use `docs/LIVE_BRINGUP.md` for the smoke-test sequence.

## Optional Clean A/B feature

The `C` key toggles a reset-off conditioner shared by live PCM and clip replay,
before the existing Normal/FIR selector. The input plot and stored clips stay
raw, and the HDMI footer shows `C CLEAN ON/OFF` during playback. Its initial
implementation uses a 1/32 DC tracker and a mild treble shelf; it is an
untuned experiment and does not claim to remove downstream analog hiss.
RTL, firmware, USB/UART controls, AXI CONTROL bit 2, the coherent HDMI
snapshot, tests, and the A/B procedure are implemented on the feature branch.
Physical audio/toggle acceptance remains pending until the branch build is
tested on the Urbana board.

- The Clean build completed Vivado 2022.2 synthesis, routing, bitstream, and
  hardware export. Routed timing is +1.123 ns setup and +0.025 ns hold, with
  zero failing endpoints. Utilization is 5,506 LUTs, 5,663 registers, 57 BRAM
  tiles, and 9 DSPs. DRC has zero errors and one DSP input pipelining advisory.
- All 20 RTL benches and both bundled GCC firmware/USB tests passed. Vitis
  rebuilt the application against the matching XSA; the package audit verified
  the embedded bitstream, XSA, ELF, BSP, and imported firmware sources.

### USB keyboard bring-up

- Read the MAX3421E bus state recorded on attach and detach so enumeration
  can proceed when the sample command's readback stays set.
- Wait for the receive FIFO to publish a packet after an IN transfer and
  drain pending packets before starting an endpoint-zero request.
- Added the UART `U` command to show controller status, the enumeration
  step and transfer result, and receive byte counts.
- Extended the USB regression test to cover the sample-command readback,
  delayed receive-ready, and a leftover two-byte packet. Rebuilt and
  verified the MicroBlaze ELF against the original combined XSA and BIT.

## HDMI dashboard and USB keyboard baseline

- HDMI has side-by-side 256-sample input and output plots. Each plot spans
  about 16 ms at 16 kHz. The plots share a fixed vertical scale and clip
  at their edges. The capture windows are independent.
- The center rings follow input and output peak levels. The controls show
  Normal or FIR, enabled/muted/disabled state, output level, and gain.
  These values come from the frame-synchronized hardware state.
- A live-only AXI GPIO maps to the onboard MAX3421E host controller.
  MicroBlaze enumerates directly attached USB boot keyboards and forwards
  their key reports to the same audio controls as UART.
- All 14 RTL benches passed, including 330 checked PCM results and both
  rendered traces in the AXI/audio/graphics integration test. The FIR
  unit bench confirms moving-average rejection of a 1 kHz tone with DC
  retained and high-pass rejection of DC with that tone retained.
- Host C driver and USB tests passed, including full-/low-speed enumeration,
  key reports, held keys and hotplug in the modeled SPI/USB connection.
- The combined dashboard and USB implementation met routed timing in
  Vivado 2022.2: +0.144 ns setup, +0.025 ns hold, and zero failing endpoints.
  CDC reported 14 informational synchronizer crossings and no warnings.
  Resource use was 3,725 LUTs, 2,959 registers, and 8 DSP48 blocks.
- The FPGA was visible over JTAG early in this build. The programming
  connection disappeared before board acceptance. The new build still
  needs physical HDMI and keyboard tests. Audible microphone playback was
  confirmed on the prior UART-controlled build.

## Board-tested standalone audio

The Urbana standalone A/B test produced intelligible speech with the CIC
converter. The latest path uses CIC decimation from 2 MHz to 80 kHz, a
129-tap decimating low-pass FIR to 16 kHz, and fractional headphone PWM.
The onboard checks found a quieter background with fractional PWM and the
expected softer sound with SW0 set to the systolic moving-average effect.
The latest bypass ILA comparison found zero playback clamp hits. A low
residual noise floor remains audible.

The standalone and live tops share the audio preprocessing, FIR, and
headphone output. Live UART startup volume is 128/255. Integrated
headphone and HDMI listening acceptance uses the matching live artifacts.
All 16 RTL benches passed. The live implementation met timing with
1.819 ns setup slack and 0.023 ns hold slack.

## Previous live audio integration

On December 6, 2026, pulled partner commit `08a2cf0` with the actual PDM,
PWM and four-PE/16-tap FIR subsystem. Inspected its ports, signed arithmetic,
capture timing, reset and coefficient policy against the existing AXI,
firmware and graphics interfaces. Preserved the audio RTL.

The live top connects the FIR and audio I/O to the existing MicroBlaze,
AXI and HDMI block design. The synthetic debug target remains separate.
The live target builds its own BIT/XSA and uses a separate Vitis workspace
for the matching firmware. See README for the commands.

Vivado 2022.2 validated and generated the live block design. All 23 ports
on its generated wrapper match the live top. Fourteen behavioral benches
passed, including microphone-to-PWM playback, disabled/idle coefficient
writes, in-flight drain and deadline counting, AXI and HDMI graphics.

The added `tb_voicelab_system` connects the real AXI slave, audio pipeline,
both level detectors and graphics. It programs a signed high-pass preset,
rejects an enabled coefficient write, changes mode in flight, changes gain
and mute, compares 349 PCM results to an independent reference, and checks
768 raw plus 768 processed waveform pixels. Zero deadline misses. The
existing 13 unit benches passed again locally; the firmware host tests also
passed. Evidence is copied under `build/live/tests` by the package verifier.

The live Vitis application compiles against the generated 100 MHz platform
and actual `XPAR_VOICELAB_0_BASEADDR=0x44A00000`, UART 115200. Its size is
8,100 bytes text + 320 data + 3,108 bss = 11,528 bytes within 32 KiB. The
firmware banner now states the disabled/muted startup and E enable action.
The updated Vitis refresh script also copies the current repository C/header
sources before rebuilding, preventing stale imported firmware.

The complete live design passed Vivado 2022.2 synthesis, placement,
routing and bitstream generation. Its matching BIT/XSA/ELF and reports are
under `build/live/`. See [live bring-up](LIVE_BRINGUP.md) for programming.

| Final live metric | Result |
|---|---|
| Setup WNS / TNS | +0.200 ns / 0 ns |
| Hold WHS / THS | +0.018 ns / 0 ns |
| Unconstrained internal endpoints / registers without clocks | 0 / 0 |
| CDC | 13 informational synchronized crossings; 0 warnings or critical findings |
| Whole-design LUTs / flip-flops | 3023 / 2801 |
| RAMB36 / RAMB18 | 8 / 3 (two waveform buffers and one PDM lookup) |
| DSP48 | 8 total; 5 in audio (four FIR PEs and gain) |
| DRC | 0 errors; one DPIP-1 gain-DSP input-pipelining performance advisory |

The final netlist audit confirms five audio DSP cells (four FIR PEs plus
gain), both waveform RAMB18 memories, their registered write controls, and
no unresolved black boxes. The final firmware refresh and package verifier
pass: the XSA's embedded bitstream matches the delivered BIT byte for byte,
the Vitis platform contains that same XSA, and the copied ELF/current
firmware sources match the build. See `build/audit_live.log`,
`build/update_live_vitis.log` and `build/live/manifest.json`.

The DPIP-1 advisory recommends another gain input pipeline stage for
performance; the present implementation meets the actual 100 MHz timing
constraints. No timing exceptions were added to hide internal audio paths.
The input-delay checks list asynchronous UART/reset and the microphone
return, and the output-delay checks list pin-level audio/UART/HDMI signals;
there are no unconstrained internal endpoints. Review the full reports
before changing clock rates or external interfaces.

Physical board acceptance remains pending: the local hardware-server scan
found no connected JTAG targets. Check audible bypass/FIR, mode and preset
changes, HDMI raw/processed traces, reset and deadline status on the
Urbana. UART controls are available. USB host enumeration still requires
the actual Lab 7 USB host hardware and software stack.

## Synthetic debug milestone (December 5, 2026)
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

See the live integration section above for the remaining checks.
