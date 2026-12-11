# DDR3 clips at 40 kHz

The `ddr` target uses the Urbana's DDR3 for three 120-second clip slots.
Each stores up to 9,600,000 bytes of mono signed 16-bit PCM. Clip metadata
is volatile and reset clears the library. The `live` target keeps the
16 kHz BRAM implementation.

The existing 2 MHz microphone clock and 80 kHz CIC/FIR intermediate path
are retained. Taking every second low-pass result yields 40 kHz: one PCM
sample every 2,500 clocks at the 100 MHz audio clock. The
6.5 kHz capture filter and board analog audio output still limit audible
bandwidth. The programmable FIR's frequency response scales with the
sample rate. Its 16-tap moving-average preset has its first null at
2.5 kHz on DDR, versus 1 kHz on the BRAM target.

The FPGA packs four samples per 64-bit transfer and replays them at the
audio sample cadence. SmartConnect crosses to the memory controller's
clock. The controller uses [Real Digital's Urbana DDR3 configuration](https://www.realdigital.org/doc/496fed57c6b275735fe24c85de5718c2).

## Effects at 40 kHz

Robot keeps a 100 Hz carrier by toggling polarity every 200 valid samples.
Its DC tracker uses a slower per-sample update than the 16 kHz path. Echo
keeps its 250 ms delay by storing 16,384 samples and reading the sample
10,000 positions behind; the 16 kHz path uses 4,096 entries and 4,000 samples.
The implementation clears validity bookkeeping at a live/replay boundary and
at the first decoded sample of each replay. DDR prefetch samples and an
underrun fallback remain tagged as live audio; the final decoded sample stays
tagged as replay. Clean and these source markers have matching pipeline delay.
The independent speed register steps replay source positions at 0.50x through
2.00x in 0.25x increments using sample repeats/skips; this changes pitch and
clip duration while the output sample cadence remains 40 kHz. The default is
1.00x, and changing the rate mid-playback takes effect on the next emitted
sample without resetting the fractional source-position phase.

The FIR coefficients are unchanged, so their frequency responses scale with
sample rate. The 16-tap moving-average preset's first null is 2.5 kHz at 40 kHz
(1 kHz at 16 kHz). The shared spectrum client's bin 8 is 2.5 kHz with 312.5 Hz
spacing at 40 kHz (1 kHz with 125 Hz spacing at 16 kHz). Each 256-sample HDMI
waveform view spans 6.4 ms at 40 kHz, instead of 16 ms at 16 kHz.

## LMS noise-cancellation demonstration

The DDR target includes a reset-off A/B demonstration. Press **N** to add a
deterministic one-sample-delayed, half-scale noise copy after the live/clip
source mux. Press **A** to enable the shared-array LMS canceller. With N on and
A off, the headphones receive the noisy source; with both on, the adaptive
filter subtracts its reference estimate. A is ignored unless N is on, and the
HDMI status reports `A NO REF` in that case. Turning A off does not turn off
the injected noise. CONTROL bits 3, 4, and 6 retain their settings across E/D,
mute, Clean, playback, and coefficient-load transitions. The 16 kHz target
does not expose the demo controls in firmware or HDMI.

The reference runs continuously while disabled, and sample/source tags travel
with their PCM. The bench verifies 384 board-cadence samples, three spectrum
bins, zero deadline misses, and lower accumulated error after adaptation.
This deterministic demo checks arithmetic and runtime controls; it does not
model Urbana microphone noise or establish acoustic cancellation quality. A
board A/B remains necessary for the physical input/output path.

Run from the repository root with Vivado and Vitis 2022.2. These commands put
the integrated Robot/Echo/LMS artifacts in a separate directory, leaving the
upstream DDR package in `build/ddr` intact. Adjust the external workspace paths
if desired.

```powershell
& ./scripts/build_all_live.ps1 -Target ddr `
  -VivadoBin 'C:/Xilinx/Vivado/2022.2/bin' `
  -VitisBin 'C:/Xilinx/Vitis/2022.2/bin' `
  -ProjectDirectory 'C:/Users/knpla/Documents/Codex/vllms/vivado' `
  -OutputDirectory "$PWD/build/ddr_lms" `
  -VitisWorkspace 'C:/Users/knpla/Documents/Codex/vllms/vitis'
& 'C:/Xilinx/Vitis/2022.2/bin/xsct.bat' scripts/program_live.tcl `
  tcp:127.0.0.1:3121 ddr "$PWD/build/ddr_lms"
```

The integrated DDR build emits matching `voicelab_ddr.bit`, `.xsa`, and `.elf`
files, reports and a source/artifact manifest under `build/ddr_lms`.
The XSA includes the bitstream; the package script checks the embedded BIT,
Vitis platform and ELF against the current firmware source. Upstream
`build/ddr` files are the package from commit `41112ae`, not this local
Robot/Echo build.

1. Send **S** over UART at 115200 8N1. Look for `DDR ready=1 error=0 rate=40000`.
2. Press **E**, select a slot with **3**, **4** or **5**, and use **R** to
   record and stop. Try a clip longer than four seconds. The slot becomes
   occupied after its final DDR response, and HDMI shows whole seconds.
3. Press **P** and check the full playback. Keys **2/6/7** independently toggle
   FIR/Robot/Echo and can be stacked; **1** clears effects and Clean/LMS. Test
   `[ / ]` over the 0.50x..2.00x speed range. Check the 250 ms Echo repeat,
   HDMI speed/effect indicators, DDR error status and `missed=0` over UART.
   **T** toggles the Schroeder tail after Echo; compare T off/on and use **S**
   to check `reverb=0/1`. The tail continues as playback returns to live audio.

In the DDR variant, the clip status register (`0x28`) sets bit 31.
Register `0x2c` reports calibrated in bit 9, a storage error in bit 8,
and the active duration in seconds in bits 7:0. Per-slot durations at
`0x38` use seconds. The legacy sample-count field saturates at 65,535.
A failed DDR write prevents the clip from becoming occupied, and a
playback underrun returns to the live microphone.
