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

Those figures describe the partner's upstream DDR package before the local
Robot/Echo and shared-FIR integration. The fresh combined DDR build results
are recorded below; its bitstream and package are kept separately under
`build/ddr_robot_echo/`.

Physical DDR calibration and audio recording/playback are pending. The
final local JTAG scan found no connected board.
See [DDR3 build and board check](DDR_CLIPS.md).

## Shared FIR and spectrum accelerator

The live RTL uses the four FIR PEs for a background 1 kHz DFT bin.
Focused Vivado simulation checked the complex bin, FIR equivalence
under contention, and zero audio deadline misses at the live PCM cadence.
See [Shared FIR and spectrum accelerator](SHARED_DSP.md) for details.
The board programming files predate this change.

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

## Robot and Echo audio effects

The live effect register is a three-bit mask: bit 0 FIR, bit 1 Robot, bit 2
Echo. Each effect can be combined; the ordered path is FIR→Robot→Echo after
optional Clean/LMS and before volume/mute. Robot inverts signed PCM polarity
every 80 valid samples at 16 kHz. Echo adds a half-amplitude delayed copy from
a 4,096 x 16-bit BRAM with a 4,000-sample delay. Keyboard `2/6/7` toggles the
effects, and key `1` clears the effect mask plus Clean/LMS.

- The full 23-bench Vivado 2022.2 regression passed. Integrated checks cover
  Robot's 80-sample polarity interval, mode/gain/mute changes while samples
  are in flight, Echo's exact 4,000-sample impulse delay, replay restarts,
  source-boundary behavior, all four modes, and zero audio deadline misses.
  Both bundled GCC firmware/USB tests passed, including USB key 6/7 delivery.
- The actual simulation-rendered dashboard is
  `build/tests/current/graphics_preview.png`; Echo is highlighted and volume
  is 128. Renderer tests check mode/status labels and volume values 0, 128,
  and 255.
- Vivado routed the live xc7s50 design with +0.552 ns setup and +0.032 ns hold
  slack, zero failing endpoints, and zero route errors. The post-route audit
  found the expected two Echo RAMB36 cells, six audio-path DSP48 cells, and two
  waveform RAMB18 cells. Whole-design utilization is 58 RAMB36 plus 2 RAMB18
  (59 RAMB36-equivalent tiles) and 9 DSPs. Routed DRC reports zero errors; it
  retains one DSP input-pipelining advisory on the volume multiplier. Power
  estimation also reports a high-fanout-reset activity advisory because the
  vectorless run treats reset as asserted for an extended interval.
- Vitis 2022.2 rebuilt the firmware against the matching XSA. Package checks
  verified the embedded BIT, XSA, ELF, and imported firmware sources.
- Physical board acceptance for the Robot/Echo controls and sound remains
  pending; see `docs/LIVE_BRINGUP.md` for the Urbana test sequence.

### Integrated 40 kHz DDR3 target

The same four audio modes, Clean stage, shared FIR/spectrum accelerator,
HDMI dashboard, and USB/UART controls are integrated with the 40 kHz DDR clip
library. Robot uses a 200-valid-sample half-period (100 Hz polarity cycle),
and Echo uses a 10,000-sample delay with a 16,384-sample signed PCM buffer.
The spectrum display retains bin 8, which is 2.5 kHz at this sample rate.
DDR replay samples and clip-start markers are tagged through Clean; the final
replay sample remains tagged until consumed, while live and underrun samples
are untagged so Echo restarts at each source boundary. DDR storage remains
volatile, and actual MIG calibration/record/playback still requires board
acceptance.

- Full 28-bench XSim regression and both GCC host tests passed. The suite
includes 40 kHz cadence, DDR tags/capacity/backpressure, all four audio modes,
Robot's signed DC-tracking model and settling, Echo's exact 10,000-sample
delay, and the 16 kHz baseline checks. No DDR record/replay pipeline-level
simulation is claimed; storage tags are tested at the DDR library boundary
and Clean/source-boundary alignment is tested in the BRAM integration bench.
- Vivado 2022.2 routed and generated the matching BIT and XSA. Final timing
summary is +0.193 ns setup and +0.017 ns hold, with no failing endpoints.
Utilization is 17 of 75 BRAM tiles and 9 DSP48E1 cells. The implementation
audit confirms all eight Echo RAMB36 cells, both waveform RAMB18 cells,
the DDR address pins and synchronized calibration status.
- DRC has zero errors and 11 warnings: ten DSP input-pipelining performance
advisories (nine for the shared FIR PE inputs and one for gain), plus the
MIG `REQP-1709` PLL clock-buffering warning. These are not suppressed.
CDC report counts match the upstream DDR design: 20 CDC-3, one CDC-8, one
critical CDC-10 on the vendor MIG reset path, and 217 SmartConnect CDC-15
FIFO data warnings. This integration adds no CDC findings. Vivado's
vectorless power report also warns that reset activity may be inaccurate.
- Vitis 2022.2 built the application from the fresh XSA. Firmware size is
17,028 bytes text, 320 data and 3,700 BSS (21,048 bytes total). The package
check verified the XSA-embedded BIT, platform XSA, ELF and imported firmware
sources. Fresh local deliverables and reports are in
`build/ddr_robot_echo/`; the upstream `build/ddr/` package remains separate.
- Physical DDR calibration, audio, and HDMI acceptance remain pending. This
build was not programmed onto the Urbana board.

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

## DDR/LMS A/B demo integration (December 10, 2026)

The partner DDR3 branch is integrated in the isolated `feature/lms-ddr3` worktree. DDR builds now expose two independent, reset-off controls: `N` enables a deterministic one-sample-delayed half-scale noise reference, and `A` enables LMS cancellation through the existing shared four-PE systolic array. With `A` on and `N` off, there is no independent reference and the UI reports `A NO REF`; both controls are masked off in the 16 kHz BRAM build. UART, USB keyboard, AXI control, and HDMI status support the toggles. This is an A/B demonstration path, not an adaptive microphone noise-canceller claim.

The final DDR target was built with Vivado/Vitis 2022.2. The 29 RTL testbenches pass, including the focused LMS/provenance test (`384 PCM`, 3 spectrum bins, deterministic residual 262144 to 212564, worst measured input-to-output latency 65 clocks). Firmware host and USB tests pass. Vivado synthesis, routed implementation, and bitstream generation pass. The routed report gives setup WNS **+0.169 ns** and hold WHS **+0.017 ns**, with zero failing endpoints, TNS, or THS. Utilization is 16 RAMB36E1, 2 RAMB18E1, and 9 DSP48E1 total. Netlist audit confirms exactly 4 DSP48E1 cells in `audio_i/fir/mac/array_i`, 384 LMS weight registers, and 8 RAMB36E1 cells for the 16,384-sample Echo delay.

The routed DRC has 0 errors and 11 inherited warnings: 10 DPIP-1 DSP input-pipeline performance advisories and the MIG PLLE2_ADV REQP-1709 clock-buffer advisory. CDC findings match the existing DDR baseline: 20 CDC-3 informational, 1 CDC-8 warning, 1 CDC-10 critical on the MIG reset path, and 217 CDC-15 warnings in generated SmartConnect FIFOs. No new DRC/CDC findings were observed.

Matching outputs are `build/ddr_lms/voicelab_ddr.bit`, `build/ddr_lms/voicelab_ddr.xsa`, and `build/ddr_lms/voicelab_ddr.elf`. `build/ddr_lms/manifest.json` verifies their hashes and the final source/test/report hashes; all three hardware/software artifacts match. The ELF size is 21,464 bytes (text 17,448, data 320, BSS 3,696). Actual DDR calibration, audio playback, and the N/A board A/B remain pending Urbana testing; simulation does not establish board acceptance. No board was programmed and no changes were pushed.

## Clip playback speed and stackable effects

The `feature/playback-speed-effects` branch adds seven saved-clip source rates
(0.50x through 2.00x in 0.25x steps, default 1.00x) at AXI offset `0x14`.
Nearest-neighbor source repeats/skips change clip pitch and duration while live
PCM cadence remains 40 kHz. Effect-mask bits 0/1/2 independently select FIR,
Robot, and Echo, and combinations run FIR→Robot→Echo. Key `1` clears those
effects plus Clean/LMS while preserving enable/mute, volume, playback rate, and
the independent DDR demo-noise setting. The HDMI dashboard shows the numeric
rate and simultaneous effect highlights; UART status reports the actual rate.

All 31 RTL testbenches pass, and the two bundled GCC firmware/USB tests pass.
Coverage includes all seven rate codes; BRAM 0.5x/1x/2x replay; DDR speed changes
across a 64-bit word; one-shot clip-start tags, rate-counter bounds and underrun
tags; AXI rate/mask read-write; and a 4,001-sample stacked FIR→Robot→Echo
scoreboard with an exact 4,000-sample delayed repeat. The LMS pipeline test also
passes (384 PCM samples, 3 spectrum bins, zero deadline misses). The rendered
HDMI frame preview is `build/tests/current/graphics_preview.png` (FIR+Echo,
1.75x, volume 128). The package manifest records all 31 PASS logs.

Fresh Vivado/Vitis 2022.2 outputs are under `C:/Users/knpla/Documents/Codex/vlspeed`:
project `vivado_ddr/voicelab.xpr`, DDR BIT/XSA/ELF in `build/ddr_speedfx/`, and
workspace `vitis_speedfx/`. The final matching package passed `scripts/package_live.py`;
its manifest contains 149 hashes with zero mismatches. Firmware size is 22,104
bytes total (text 18,084, data 320, BSS 3,700).

The routed design uses 12,736 LUTs, 11,799 registers, 16 RAMB36E1 plus 2
RAMB18E1, and 9 DSP48E1. The Echo instance uses 8 RAMB36E1. Post-route
`phys_opt_design -directive AggressiveExplore` produced global setup WNS
**+0.039 ns** and hold WHS **+0.015 ns**, with zero TNS/THS and zero failing
endpoints. The matching BIT was regenerated from that optimized routed design
and the XSA embeds the same BIT. To reproduce the timing recovery after routing,
run `scripts/physopt_routed_ddr.tcl` against the generated DDR project; it saves
pre/post optimization DCPs, fresh timing/utilization/CDC/DRC/bus-skew reports,
and exports the checked BIT/XSA pair. Vivado 2022.2 automatically selects
post-route physical optimization on the open routed design; do not pass the
unsupported `-post_route` option.

DRC has zero errors and 11 warnings: 10 inherited DSP input-pipeline
performance advisories and the MIG PLL output-buffer advisory. CDC findings
match the upstream DDR project: 20 CDC-3 informational, one CDC-8 warning, one
CDC-10 critical finding on the MIG reset path, and 217 CDC-15 SmartConnect FIFO
warnings. No new DRC/CDC findings were introduced. These generated-IP findings
remain visible in the reports. Hardware-server/JTAG and physical board
acceptance were not performed; DDR calibration, recording/playback, audio
quality, and HDMI operation still require Urbana testing. No board was
programmed and nothing was pushed.

## Dynamic range compression with playback speed and stacked effects

The combined local build applies the compressor after FIR, Robot and Echo
and before manual volume. **V** toggles it from UART or USB. It starts off.
UART **S** shows the current setting as `comp=0` or `comp=1`. CONTROL bit 5
is shared by the BRAM and DDR builds. DDR demo noise and LMS retain bits 3
and 4. Clip recordings still capture pre-effect PCM.

The 100 MHz audio path shares one four-PE array between the capture FIR,
programmable FIR, LMS, gain and spectrum. The 40 kHz combined simulation
checked 384 PCM results, three spectrum windows, and completion counts for
all five clients. Its maximum audio latency was 80 clocks out of 2,500
available per sample, with zero missed samples. All 32 RTL benches and both
host firmware/USB checks passed.

The new DDR project met routed setup and hold timing on the first pass,
at +0.124 ns and +0.020 ns respectively, with no failing endpoints. It uses
17 of 75 BRAM tiles and 7 of 120 DSP blocks across the full design. DRC
reported zero errors and 10 advisories. CDC findings retain the same counts
as the previous DDR build, including the existing critical MIG reset path.
Program only the matching hardware and firmware from `build/ddr_dynamics`.
Urbana calibration, USB, HDMI and listening checks remain pending.

## Schroeder reverb, stop control and compressor status (December 11, 2026)

This local combined DDR build includes the earlier compressor, playback speed, stacked FIR/Robot/Echo effects and LMS demo, plus a V playback stop control, HDMI compressor status, and the new Schroeder reverb on `T`. Reverb runs after Echo and before compression/gain/mute. The stop command drains or discards any outstanding DDR read before replay restarts; the regression covers stop/restart, effects, and clip-boundary behavior. The final existing Vivado project was rebuilt in place. A fresh global synthesis was used because the previous module-reference OOC checkpoint was stale; the linked synthesized design was checked for the registered meter before implementation. The BD returned to its original hierarchical synthesis mode after the build.

All 33 RTL benches and both GCC host firmware/USB tests pass. The new reverb bench checks its impulse response and abort/re-enable path. The pipeline test covers 40 kHz contention and the existing LMS/reference path. The HDMI preview remains at `build/ddr_reverb/graphics_preview.png`.

Fresh Vivado/Vitis 2022.2 artifacts are in `build/ddr_reverb/` (`voicelab_ddr.bit`, `.xsa`, `.elf`). They were generated from the same routed design and refreshed in the existing `vitis_dynamics` workspace. Exact routed timing is setup WNS **+0.114 ns** and hold WHS **+0.032 ns**, with zero failing endpoints. The routed design uses 20 RAMB36E1 plus 2 RAMB18E1 (21 BRAM tiles) and 7 DSP48E1 total. Hierarchical audit shows four RAMB36E1 for Schroeder reverb, eight for Echo, and exactly four DSP48E1 in the shared FIR array. The MicroBlaze ELF is 22,440 bytes (text 18,424, data 320, BSS 3,696). The package manifest verifies matching BIT/XSA/ELF and includes the 33 PASS logs.

Routed DRC has zero errors and one inherited MIG REQP-1709 clock-buffer warning (down from the earlier DDR report set); CDC counts match the prior DDR build: 20 CDC-3 informational, one CDC-8 warning, one CDC-10 critical MIG reset-path finding, and 217 CDC-15 generated SmartConnect FIFO warnings. No new CDC findings were observed. The MIG DDR calibration and board-level stop, reverb-tail, audio and HDMI behavior still require Urbana testing; no board was programmed and nothing was pushed.

## Reactive particles HDMI integration (December 11, 2026)

Integrated partner commit `9536a82` into the current local DDR feature branch. The HDMI renderer now derives amplitude, frequency-band, onset and contour features from the processed PCM output, synchronizes a 96-bit feature snapshot into the pixel clock domain, and animates the octagonal contour and particle field during vertical blanking. Existing clip library, input/output waveform panes, peak meters, output-level and volume bars, playback-speed display, mode highlights, and status/key legends remain in the frame. The existing Vivado project now includes the three particle RTL modules. Its block-design synthesis mode was restored and verified as `Hierarchical` after the fresh build.

Verification completed: all 34 RTL benches passed under XSim 2022.2, including the particle, graphics-frame and UI renderer checks; both GCC firmware and USB host tests passed. The graphics bench confirmed the particles stay within the visualizer region, checks a captured 640x480 frame, and verifies the current stacked mode, playback speed, clip, compression and reverb displays. The reviewed simulation frame is `build/ddr_reverb_particles/graphics_preview.png`.

The matching routed BIT, XSA and ELF are in `build/ddr_reverb_particles/`. Routed timing is setup WNS **+0.228 ns** and hold WHS **+0.024 ns**, with zero failing endpoints. The design uses 17,533/32,600 LUTs, 14,435/65,200 registers, 20 RAMB36E1 plus 2 RAMB18E1 (21 BRAM tiles), and 7 DSP48E1. Hierarchical audit confirms four RAMB36E1 for reverb, eight for Echo, and four DSP48E1 in the shared FIR array. The MicroBlaze ELF is 22,440 bytes (text 18,424, data 320, BSS 3,696). The package manifest has 161 source/artifact hashes and verifies that the embedded XSA bitstream, standalone BIT, refreshed Vitis platform and ELF match; it also includes all 34 PASS logs.

Routed DRC has zero errors and one inherited MIG REQP-1709 clock-buffer warning. CDC findings match the existing DDR build: 20 CDC-3 informational, one CDC-8 warning, one CDC-10 critical MIG reset-path finding, and 217 CDC-15 SmartConnect FIFO warnings. Synthesis completed with zero errors and zero critical warnings; Vivado reported unused low input bits on the particle-shape module and generated-IP warnings. No board was programmed; DDR calibration and Urbana audio/HDMI acceptance remain pending.
