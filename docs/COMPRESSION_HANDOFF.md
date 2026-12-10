# VoiceLab compression and shared systolic array handoff

This change builds on the DDR3 clip branch and includes Krishna Nathan's
latest published change at integration time, `41e0063` (optional Clean).
The shared datapath uses Krishna's published `systolic_array.sv` and
`fir_pe.sv` from `08a2cf0`, with their existing RTL interface.

## DDR3 release package

Download all three files from [build/ddr](../build/ddr) on this branch:
`voicelab_ddr.bit`, `voicelab_ddr.xsa`, and `voicelab_ddr.elf`. They target
the 40 kHz Urbana build. The manifest in that directory records the hashes
and the matching test logs. Vivado Hardware Manager uses the BIT, and Vitis
uses the XSA and ELF to run the current controls.

## Try it on Urbana

- Build the live (`live`, 16 kHz BRAM) or DDR3 (`ddr`, 40 kHz) target in
  Vivado and Vitis 2022.2. Use the BIT, XSA and ELF from the same revision.
- Press **E** to enable audio and **V** to toggle compression from USB or
  UART. Compression starts off. **S** on UART reports `comp=0` or `comp=1`
  and the deadline miss count. **1** and **2** still choose Normal and FIR,
  **C** still chooses Clean, and **+/-** still control output volume.
- Compare the HDMI input and output traces with a source above the
  threshold. The input trace and the saved clip contain PCM before effects.
  The output trace and output meter show PCM after compression and manual
  volume, before the Urbana jack's centering, boost and clamp. Use a
  high-level test signal and fixed volume to compare peaks. Use a low manual
  volume for a headphone A/B so the jack clamp masks less of the change.
- Replay a clip and toggle **V** again to compare the same recorded input.
  Check that `missed=0` at the selected sample rate.

## Merge into a separate top

1. Bring in the source changes from `arnav/shared-array-compression`.
   Bring in [audio_mac_scheduler.sv](../rtl/audio_mac_scheduler.sv),
   [audio_output_gain.sv](../rtl/audio_output_gain.sv), and the capture,
   FIR controller/wrapper and pipeline changes together. The scheduler
   instantiates the only array in `audio_pipeline`. The standalone FIR
   and PDM wrappers still provide their own array when used independently.
2. Keep all audio clients, the array, and AXI controls on the existing
   100 MHz audio clock. Connect `audio_pipeline.compress_enable` to
   `voicelab_bd_wrapper.compress_enable`, driven by CONTROL (offset `0x00`)
   bit 3. The updated [project Tcl](../scripts/create_project.tcl) exposes
   that bit. Regenerate the BD wrapper so Vivado picks up the new port.
   For a top without MicroBlaze, drive or tie off the same input directly.
3. Copy the [firmware changes](../firmware), using `AUDIO_COMPRESS = 8`,
   including the USB boot HID mapping for V (`0x19`). Save and restore bit
   3 along with the other control bits when loading FIR presets. No mode
   numbers, coefficient addresses, waveform ports or storage formats change.
4. To rebuild from a fresh checkout run `./scripts/build_all_live.ps1 -Target
   ddr` (or use `-Target live`). The script regenerates the hardware project
   and builds the MicroBlaze firmware against the new XSA. See
   [the DDR3 bring-up notes](DDR_CLIPS.md) for board wiring and programming.

## Arithmetic and handshake

With default sizing the sole array has four PEs, signed 16-bit samples,
signed 18-bit coefficients and 42-bit partial sums. Client 0 runs the
129-tap Q17 capture FIR, client 1 runs the 16-tap programmable FIR (Q15 by
default), and client 2 applies compression and manual volume. Every filter
group carries its previous accumulation in `initial_sum`. Scalar gain
passes use lane 0, zero the other lanes and start from a zero sum. The
scheduler leaves each controller responsible for its own post-MAC shifts
and saturation.

A client holds its operands and `valid` through a rising edge with
`ready`. The scheduler captures them, pulses `start`, then holds the
array inputs through its `done`. Only the owner receives a completion
pulse, and only that pulse qualifies the shared `result`. Capture has
first priority, followed by programmable FIR and output gain. PCM input
continues without backpressure. At 40 kHz each output period is 2,500 audio
clocks, and the 80 kHz CIC-to-FIR input period is 1,250 clocks. The capture
client has to finish one output's MAC passes before the next input updates
its history. Keep those deadlines if changing array width, clock or rate.

The compressor sees Normal or FIR output after optional speech cleanup.
It tracks the magnitude peak with immediate attack and exponential release
(approximately 64 ms at 16 kHz and 51 ms at 40 kHz per time constant).
The hard knee starts at magnitude 8192. Above it the target envelope is
`8192 + ((envelope - 8192) >> 2)`, a 4:1 slope in linear PCM amplitude.
A 14-cycle unsigned fractional divider forms Q14 attenuation for the
array. The output controller applies manual volume on a second pass when
needed. Below threshold, the compressor passes the sample exactly when
the release envelope is also below threshold. There is no makeup gain.
Magnitude detection, comparison, division steps, CIC add/subtract, shifts
and state/control logic are local. All run-time audio multiplications in
the integrated datapath are in the array PEs.

## Verification

The Vivado simulator test `tb_audio_compression` compares signed PCM to
an integer reference and checks the capture, FIR and gain clients of the
shared scheduler. All 24 Vivado testbench tops passed, including system
video, Clean, DDR transfers, 40 kHz cadence and clip playback. Run the
compression test with `./scripts/run_tests.ps1 -TestNames
tb_audio_compression`. The firmware test exercises both UART-style and USB
key handling and verifies the compressor bit survives FIR load and enable/
disable. The DDR audio subsystem synthesized to one array using four
DSP48E1 blocks. Out-of-context routing on the Urbana Spartan-7 met 100 MHz
with +2.385 ns setup slack and +0.101 ns hold slack. Board listening and HDMI
observation are the final hardware checks. The integrated DDR3
implementation met setup (+0.364 ns) and hold (+0.023 ns) timing and
confirmed all four audio DSPs belong to the shared array.

Codex assisted with implementation and verification.
