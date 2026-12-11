# Shared FIR, LMS, reverb and spectrum accelerator

The integrated audio RTL uses one systolic array for FIR, LMS, reverb and
spectrum. The FIR computes its programmable convolution, LMS estimates and
subtracts a reference signal, reverb performs scalar Q15 products for its
feedback sections, and spectrum measures a complex DFT bin. A standalone FIR
build keeps the original width and timing with optional clients disabled.

## RTL changes

| File | Role |
|---|---|
| `rtl/fir_controller.sv` | Holds its prepared group and request in START until the scheduler accepts it. Tap order, scaling, coefficient writes, and saturation are preserved. |
| `rtl/shared_dot_product.sv` | Owns the single systolic array. Snapshots the selected owner, seed, and operand vectors before array start, then routes completion to the group owner. |
| `rtl/spectrum_bin.sv` | Captures 128 samples and computes the real and imaginary terms in separate passes. Loads one lane per clock and zero-pads a partial final group. |
| `rtl/fir_top.sv` | Connects the shared FIR, LMS, reverb, capture and gain users. Uses a 42-bit shared accumulator for live IO clients. |
| `rtl/audio_pipeline.sv` and `rtl/voicelab_live_top.sv` | Add opt-in spectrum/LMS clients for the DDR target; the normal 16 kHz live path does not instantiate the LMS demo. |

`fir_pe.sv` and `systolic_array.sv` retain their existing datapath and latency.
A request is accepted on a rising edge when request and ready are both high.
The scheduler snapshots its owner, seed, and operand vectors on that edge and
starts the array on the following edge. Each client keeps its request payload
stable through the acceptance edge; the scheduler owns the copy afterward.
The two FIR-related clients each retain their own running sums.

The scheduler reserves the array for FIR during sample acceptance and
processing. A spectrum group already in flight can finish, after which FIR
gets the next grant. On the default four-PE design this can add at most four
clocks to FIR completion. FIR busy reflects only FIR work, so the spectrum
client cannot directly reject an audio sample.

## LMS, reverb and spectrum clients

The scheduler prioritizes capture, FIR, LMS, gain, reverb, then spectrum. It holds
the selected operands and sends completion to that owner until the group
finishes. FIR and LMS also reserve gaps during an accepted audio sample,
so spectrum only launches background groups between real-time work. Reverb
asserts a reservation for its whole eight-product sample operation, preventing
spectrum from taking the array between its scalar MAC requests.

The DDR target has reset-off runtime controls for its LMS demonstration:
CONTROL bit 3 (`N`) adds a deterministic one-sample-delayed half-scale copy
of a continuously generated reference to the post-clip source. CONTROL bit 4
(`A`) requests cancellation using that reference. The reference and noise
continue in A/B bypass, so turning A off leaves the same noisy waveform; A
without N remains bypassed and is shown as `A NO REF`. Both controls are masked
off in the 16 kHz target. Source tags and valid strobes travel with the
conditioned PCM. The bypass uses a one-cycle register; LMS results retain the
accepted sample's source tags even if controls change while the MAC is busy.

CONTROL bit 6 (`T`) enables Schroeder reverb after Echo and before compression,
volume, and mute. It submits eight signed lane-0 Q15 operations per PCM sample
through the same array; its delay RAM uses sample-rate-specific lengths at
16 kHz and 40 kHz. `tb_schroeder_reverb` compares output and clearing against
an integer reference at both rates while the PDM capture MAC competes. Measured
input-to-output latency is 149 clocks at 16 kHz and 152 clocks at 40 kHz,
within the corresponding PCM intervals. The scheduler snapshots scalar MAC
requests before starting the shared array. The tail continues after replay
returns to the live microphone.

`tb_audio_lms_pipeline` verifies priority and owner retention with a directed
three-way contention case. Its audio case drives the PDM decimator at the
40 kHz cadence, checks a noise-only A/B interval followed by LMS cancellation,
and compares the accumulated noise error. The verified run produced 384
matching PCM outputs, three spectrum bins, zero deadline misses, 94 clocks
worst input-to-output latency, and reduced the accumulated demo-noise error
from 262,144 to 212,564. This is a deterministic RTL demonstration, not a
measurement of Urbana microphone noise or acoustic cancellation quality.

## Spectrum result

At 16 kHz PCM, bin 8 of a 128-sample window measures 1 kHz with 125 Hz bin
spacing. At the 40 kHz DDR rate the same bin measures 2.5 kHz with 312.5 Hz
spacing. The design uses a rectangular window. Each output is a
raw signed dot product with Q15 twiddle coefficients. Divide either sum by
32768 to remove the coefficient scale. The imaginary output uses the forward
DFT sign convention. Both values update together with a one-clock valid pulse.

The client uses one window buffer. It pauses spectrum capture while processing
a full window. That work normally fits into the 6,250 clocks before the next
live PCM sample. If a faster test source sends samples during this interval,
the analyzer skips them while FIR continues normally.

The live build preserves `audio_i/fir/g_spectrum/bin_real`, `bin_imag`, and
`bin_valid` as Vivado debug signals. The DDR target adds N/A controls to AXI,
UART/USB and HDMI. To regenerate it, use `scripts/create_project.tcl -tclargs
ddr <project_dir>`; no special compile switch is required. Existing programming
files predate this change.

## Verification

- `tb_fir_top` checks the baseline FIR for four and three PEs, including tap
  ordering, padding, reset, programming and saturation.
- `tb_shared_fir_spectrum` compares 129 FIR results with the spectrum-disabled
  FIR, forces a collision for the shared array, and checks both DFT outputs
  against independent sums.
- `tb_voicelab_system` exercises the spectrum client at the board PCM cadence
  while checking FIR and deadline misses with the existing AXI and HDMI paths.

All five focused Vivado 2022.2 simulations passed. The system test checked
330 PCM results, generated two spectrum windows, and reported zero deadline
misses at the board PCM cadence.

An out-of-context Vivado build of the enabled FIR/spectrum subsystem on
`xc7s50csga324-1` inferred four DSP48E1 cells and zero BRAM tiles. The
128-sample window used distributed RAM. The routed subsystem's internal
100 MHz timing had +1.189 ns setup slack and +0.096 ns hold slack. The
subsystem run did not constrain the standalone boundary ports or verify
full-board timing.

Run the focused benches from the repository root in PowerShell.

```powershell
$benches = @('tb_fir_top', 'tb_shared_fir_spectrum', 'tb_audio_pipeline_control',
             'tb_audio_pipeline', 'tb_voicelab_system')
& ./scripts/run_tests.ps1 -VivadoBin 'C:/Xilinx/Vivado/2022.2/bin' -TestNames $benches
```

AI assistance was used for RTL integration, verification, and documentation.
