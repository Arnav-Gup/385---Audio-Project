# VoiceLab Schroeder reverb handoff

The source module came from upstream commit `6d5bf11` on the Schroeder-reverb
branch. Its original CONTROL assignment was replaced for this DDR project:
CONTROL offset `0x00` bit 6 is reverb, reset off, and **T** toggles it over
UART and USB boot HID (usage `0x17`). The implementation composes with FIR,
Robot, Echo, Clean, the LMS demo, compression, and clip playback.

## Signal path and RTL contract

1. Put reverb after the Normal/FIR selection and before compression,
   manual volume, and mute. This placement lets the compressor see both
   dry audio and the tail. Capture enable and other control settings
   with each incoming PCM word. Clip replay uses the same effects path
   as the microphone. Keep the recorder's tap upstream of effects.
2. Feed signed 16-bit PCM on `sample_in` with a one-clock `sample_valid`
   when `busy` is low. Hold new PCM until the chain is ready or count a
   deadline miss using its existing policy. Include the stage's
   `busy` and `output_valid` in the pipeline reservation. Pass
   `sample_out` to the next stage with `output_valid`. For bypass,
   route the original PCM and valid directly to the next stage.
3. Use the existing audio clock (100 MHz on Urbana) and active-high
   synchronous `rst`. Connect `clear` when the effect is bypassed or
   the audio pipeline is disabled. It invalidates all delay history,
   aborts the current sample and suppresses output. A MAC already
   accepted before clear can finish at the arbiter. Drain that response
   with its original owner. Maintain one in-flight request per client
   and qualify the result with that client's `mac_done`.
4. Give reverb a shared systolic-array client. It holds `mac_valid`,
   `mac_sample` and the signed Q15 `mac_coefficient` until `mac_ready`.
   Use lane 0, zero all other lanes and the initial sum, preserve sign
   extension, and return the full signed accumulator with `mac_done`.
   Each PCM sample requires eight MAC requests. The current shared scheduler
   gives reverb service below capture, FIR, LMS, and gain, but above spectrum.
   For another scheduler, size its data path for signed 16x16 products,
   preserve the same handshake, and measure contention against the PCM
   cadence. At 40 kHz there are 2,500 audio clocks per frame.
5. Check the newer register map before assigning a bit or key. Preserve
   the reverb flag when enabling or disabling audio and when saving and
   restoring control for FIR preset writes. This checkout routes the bit
   through `audio_regs`, `audio_axi`, `voicelab_peripheral`,
   `voicelab_module`, the generated block-design wrapper, and the live
   top. Regenerate the wrapper and rebuild hardware and firmware together
   if using this exact wiring. An implementation without AXI can use a
   local control signal instead.

## Fixed-point implementation

The topology follows Schroeder's four parallel feedback combs followed
by two serial all-pass sections. See [Natural Sounding Artificial
Reverberation (1962)](https://aes.org/publications/elibrary/elibrary-page/?id=849).

| Section | 16 kHz delay (samples) | 40 kHz delay (samples) | Q15 feedback |
| --- | ---: | ---: | ---: |
| Comb 1 | 479 | 1193 | 21299 |
| Comb 2 | 593 | 1487 | 22938 |
| Comb 3 | 683 | 1711 | 23921 |
| Comb 4 | 809 | 2017 | 25231 |
| All-pass 1 | 79 | 197 | 16384 |
| All-pass 2 | 29 | 73 | 16384 |

Each comb stores `x/4 + g*d`, where `d` is the delay tap, and
contributes `d` to the wet sum. Each all-pass computes `y = d - g*x`
and stores `x + g*y`. MAC products truncate toward zero and state
writes saturate to signed PCM16. The final mix uses 75% dry and 25% wet
with arithmetic shifts. Bypass retains the original sample exactly.
Mute silences playback through the existing gain stage while the tail
continues to advance. Disable or bypass clears the tail. There is no
crossfade. The six circular sections share one synchronous RAM, with
2,672 words at 16 kHz and 6,678 at 40 kHz. Per-section fill bits hide
stale RAM contents until the first wrap. Set `RATE_40K` for the DDR
audio cadence, independently of where a future design stores clips.

## Verify after porting

Run `./scripts/run_tests.ps1 -TestNames tb_schroeder_reverb,tb_audio_axi,tb_audio_compression`.
The reverb test compares output against an integer reference at both rates,
checks the first reflection, late echoes, fixed-point extremes, bypass,
mute, history clearing, compression after reverb, and all eight shared
MAC requests per sample. Both rates completed each tested sample within
149 clocks while also running the microphone capture MAC client.
All 26 Vivado testbench tops and the firmware control test passed.
Vivado also regenerated the DDR3 wrapper with the reverb control port.
On Urbana, enable audio with **E**, toggle reverb with **T**, and compare a
short recorded clip with and without the tail. Check the deadline counter
and rehear the result with compression enabled. Existing programmed
artifacts correspond to their own source revision. Rebuild to test this RTL.

Vivado 2022.2 out-of-context routing of the 40 kHz audio pipeline met the
100 MHz clock with +1.359 ns setup and +0.070 ns hold slack. The delay RAM
inferred four RAMB36E1 blocks. The whole audio pipeline used four DSP48E1
blocks, all in the existing systolic array. Full-board timing and audible
acceptance belong to the target revision's build.

Codex assisted with implementation and verification.
