# VoiceLab — AI development handoff for Arnav

**Course:** UIUC ECE 385, Digital Systems Laboratory  
**Team:** Krishna Nathan (RTL/DSP) and Arnav Gupta (firmware, AXI and graphics)  
**Planning context:** December 5, 2026; demonstration December 11, 2026; final report December 16, 2026.  
**Immediate objective:** Complete, test on the Urbana board, and save a working baseline within the team's 36-hour sprint. This is a working engineering handoff, not a report of completed implementation.

## 0. Instructions for the receiving AI

Use this document as project context. Help Arnav implement his assigned subsystem efficiently, in small independently testable increments. Prefer reuse of the team's working ECE 385 Lab 7 Vivado/MicroBlaze/USB/HDMI infrastructure over inventing new IP. Before generating replacement RTL, inspect the actual project files, block design, XDC, top-level ports, clock/reset wiring, generated BSP headers and existing AXI slave. Do not assume the proposed filenames or ports below match the repository. Ask for the relevant files when unavailable; do not guess board pins, IP names, base addresses, or clock frequencies. Preserve working modules and original contributions. Explain code, timing, signedness, and verification sufficiently for students to understand and defend their implementation. Follow course rules and document reused code and AI assistance.

The only confirmed new RTL progress at the time of this handoff is that `fir_pe.sv` and `systolic_array.sv` have been created and tested for 1D MAC operations, as reported by Krishna. Their actual source, PE count, widths, handshake, timing and synthesis results have not been inspected here. The rest of this document is a proposed contract and implementation plan; confirm it with Krishna before locking it in. Do not tell Arnav that untested modules work.

## 1. Project history and grading priorities

The original project was an FPGA systolic-array ML accelerator. The TA felt that the project lacked sufficient original hardware-design depth and that existing ML implementations made it less compelling for this course. The team pivoted to **VoiceLab: FPGA Real-Time Voice Effects Processor**, preserving the reusable systolic compute accelerator while adding streaming DSP, hardware/software co-design and interactive HDMI graphics.

The instructor values an interactive, visually understandable physical demonstration. The team wants to demonstrate a user's live voice transformed by FPGA hardware, with the input and processed output displayed on HDMI. Krishna wants ASIC design/design-verification experience; Arnav wants meaningful embedded firmware and SoC peripheral experience.

### Latest TA feedback

- Begin with BRAM and a lower sampling rate to validate the algorithms, then scale the sampling rate and integrate DDR3.
- Use DDR3 for larger high-rate audio buffers; consider SD card for even larger/persistent data.
- Audio quality matters: clean, properly filtered audio is important for a strong difficulty/functionality score.
- Add finer-grained video output, such as audio-reactive particles.
- Aim for advanced DSP algorithms at least comparable to or more complex than ADSR-style processing on the accelerator; investigate published FPGA DSP accelerator designs for ideas.

### Team decision: baseline first, then enhancements

The baseline must be functional independently of advanced features. Save a known-good RTL commit, Vivado bitstream, corresponding hardware export/BSP and firmware ELF at baseline freeze. Use separate branches or feature flags for subsequent experiments. Do not let optional features delay the baseline.

| Mandatory baseline | Optional if time remains in baseline | After baseline only |
|---|---|---|
| Live onboard mic acquisition; PCM conversion; PWM audio output | Robot voice (ring modulation) | Improved CIC + anti-alias/compensation FIR; higher sample rate |
| Normal passthrough and systolic FIR filter | BRAM echo | DDR3 recording/long delays and SD storage |
| AXI register control and MicroBlaze firmware | Extra FIR presets, mute/gain refinements | Spectral analysis, adaptive DSP, reverb, pitch detection/correction |
| HDMI input/output waveforms, simple effect controls, volume/level indicator | Additional UI polish | Particle engine and other advanced graphics |
| Test on the actual FPGA, verify timing and save a working build | Test tone retained as debug mode | Performance optimization and advanced benchmarking |

Particle rendering was initially proposed for baseline but explicitly deferred by the team. Do not implement it before basic HDMI graphics work. The TA's difficulty suggestions are goals for the enhanced project, not claims of guaranteed points.

## 2. Hardware/software architecture

```text
                 USB keyboard / mouse (reuse Lab 7)
                               |
                   MicroBlaze firmware (Arnav)
                               |
                      AXI-Lite control/status
                               |
              configuration registers / write pulses
                               |
Onboard PDM mic --> PDM capture --> PCM decimation --> raw PCM + valid
                                                       |        |
                                                       |        +--> input display buffer
                                                       v
                         bypass / FIR / robot / echo selector + gain
                                      |                |
                     reusable 1D MAC array            +--> processed PCM + valid
                     history + coeffs + FSM                        |       |
                                                                   |       +--> output display buffer
                                                                   v
                                                              PWM audio --> onboard analog output

       input/output display buffers + level + mode --> graphics_top --> HDMI IP --> monitor
```

The audio data path runs autonomously in SystemVerilog. MicroBlaze controls configuration and reads status; it does **not** process every audio sample, bit-bang the microphone, or transmit samples to HDMI over AXI. The graphics logic observes samples without backpressuring audio. AXI is the control plane, not the sample streaming data plane.

**Board/platform:** Real Digital Urbana FPGA (Spartan-7), existing Lab 7 HDMI/USB/MicroBlaze design, Vivado/Vitis. Onboard digital PDM microphone and onboard PWM-compatible analog audio output are the baseline hardware. Use wired headphones or powered speakers, initially at low volume. No Pmod I2S2 purchase is required for baseline. The onboard analog output's limited bandwidth makes a dedicated I2S DAC a possible later quality upgrade, not a dependency. Check board documentation/XDC for actual pins and microphone capture edge.

### Proposed baseline engineering parameters

| Item | Target / assumption |
|---|---|
| Audio/system clock | 100 MHz assumed; confirm actual clock in block design |
| PDM clock | 2 MHz nominal (toggle every 25 cycles at 100 MHz); verify mic timing |
| PCM | 16 kHz mono, signed two's-complement 16-bit |
| PCM sample interval | 62.5 µs = 6,250 system-clock cycles at 100 MHz |
| PDM decimation | 125 PDM bits per PCM sample; simple boxcar/count-ones first |
| FIR | Start 4 taps, target programmable 16 taps; recommended four physical PEs reused for four groups if consistent with existing array |
| FIR coefficients | signed 16-bit, 15 fractional bits (Q1.15); accumulator 36 bits proposed for 16 taps |
| Echo (optional) | 8,192 × 16-bit BRAM ring; delay 1–8,191 samples, about 0.5 s at 16 kHz |
| PWM | 10-bit counter at 100 MHz → 97.65625 kHz carrier; latch duty at period boundary |
| Waveforms | 256 samples per channel, two channels (input/output); 1 KiB raw storage, more if double-buffered |
| Video | Reuse existing Lab 7 resolution/timing/HDMI transmitter; no new display protocol |
| Graphics | Live input and processed waveforms, mode label/highlight, audio-level bar; no particles yet |

These are proposed values, not measured results. A fixed 16-tap FIR needs only 32 bytes of sample history and 32 bytes of coefficients. BRAM is primarily for echo, waveform storage and larger working windows; DDR3 is unnecessary for baseline. Increasing sample rate raises computation/data rate, but does not automatically require DDR3 for a fixed-size FIR.

## 3. Division of labor and source-file inventory

### Krishna: audio input/output, DSP and datapath (primary owner)

| SV file | Purpose | Status |
|---|---|---|
| `fir_pe.sv` | Registered MAC processing element | Created/tested per Krishna |
| `systolic_array.sv` | 1D MAC array | Created/tested per Krishna |
| `fir_history.sv` | Shift in newest PCM sample; hold history during operation | Planned |
| `fir_coefficients.sv` | Default coefficients and programming | Planned |
| `fir_controller.sv` | Select groups, launch array, wait done, accumulate | Planned |
| `fir_top.sv` | Complete FIR wrapper, scaling/saturation | Planned |
| `pdm_capture.sv` | Mic clock, bit capture, bit-valid enable | Planned |
| `pdm_decimator.sv` | PDM → PCM, sample-valid pulse | Planned |
| `audio_pwm.sv` | PCM → PWM output | Planned |
| `test_tone.sv` | 440 Hz debug tone, removable | Planned |
| `audio_pipeline.sv` | Bypass/FIR routing, mode latch, gain, result valid, deadlines | Planned |
| `audio_saturate.sv` | Signed 16-bit clamp (may be a function instead) | Planned |
| `robot_effect.sv` | Optional ring modulation | Optional |
| `echo_effect.sv` | Optional circular BRAM delay | Optional |

History, coefficient storage, FSM and saturation may be consolidated to reduce overhead. Arnav can take PWM bring-up if Krishna is blocked, by agreement.

### Arnav: assigned implementation (primary owner)

| SV file / existing IP | Purpose | Priority |
|---|---|---|
| `audio_axi.sv` | AXI4-Lite slave wrapper; reuse working Lab 7/template transaction logic | Required |
| `audio_regs.sv` | Configuration/status register logic; may be inside AXI wrapper | Required function |
| `waveform_buffer.sv` | PCM sample storage and safe audio/video crossing | Required |
| `waveform_renderer.sv` | Map samples to screen pixels | Required |
| `audio_level.sv` | Peak detection and level snapshot | Required function |
| `ui_renderer.sv` | Buttons/labels, active mode, level bar, color/text | Required |
| `graphics_top.sv` | Composite RGB output and align pixel timing | Required |
| Existing Lab 7 HDL/IP | MicroBlaze, AXI interconnect, USB interface, pixel timing, HDMI TX, clocks/resets, fonts if available | Reuse |

**Firmware files (names proposed):** `main.c`, `audio_driver.h`, `audio_driver.c`, `usb_input.c`, `ui.c`, `filter_presets.h`. Reuse existing Lab 7 USB and graphics control code. Small files may be merged. Arnav owns the firmware, not the core sample-by-sample DSP.

### Joint ownership

`voicelab_top.sv` or the existing block-design wrapper, port and clock/reset agreements, constraints, Vivado integration, XSA/BSP/ELF synchronization, full-board tests, timing closure and baseline freeze. One person should own the actual integrated Vivado project/bitstream at a time to avoid overwriting each other's block design changes. Exchange source modules or use Git branches; keep generated artifacts tied to the correct hardware revision.

## 4. Interface contract — agree with Krishna before implementing

This is the recommended starting contract, not a description of actual existing ports. Send the final version to both AIs and both developers, including any deviations. In particular, agree on clocks, reset polarity, coefficient write semantics and gain encoding.

### Audio data and configuration boundary

| Signal | Width / representation | Direction relative to Krishna's audio subsystem | Meaning |
|---|---|---|---|
| `clk` | 1, assumed 100 MHz | In | Common audio/control clock if feasible |
| `reset` | 1, active high | In | Synchronous internal reset proposed; adapt AXI active-low reset |
| `pcm_in` | signed [15:0] | Out | Raw PCM tap after decimation |
| `pcm_in_valid` | 1 | Out | One audio-clock cycle per raw sample |
| `pcm_out` | signed [15:0] | Out | Processed PCM tap after output selection/gain |
| `pcm_out_valid` | 1 | Out | One audio-clock cycle per newly computed processed sample |
| `mode` | [1:0] | In | 0 bypass, 1 FIR, 2 robot, 3 echo |
| `volume` | [7:0] unsigned | In | Proposed 0–255 gain control, 0 silent, 255 nominal unity |
| `enable` / `mute` | 1 each | In | Proposed control semantics below |
| `coeff_we` | 1 | In | One-cycle accepted coefficient write pulse |
| `coeff_addr` | [3:0] | In | Tap 0–15 |
| `coeff_data` | signed [15:0] | In | Q1.15 coefficient bits |
| `busy` | 1 | Out | Accelerator/pipeline operation in progress (agree which) |
| `deadline_misses` | [31:0] | Out | Count of dropped/missed samples; reset clears |
| `input_level`, `output_level` | [15:0] unsigned | Produced by Arnav's level detector | Peak magnitude, 0–32768 |
| `echo_delay`, `echo_gain`, `robot_phase_inc` | proposed below | In | Optional effects controls |

**Valid semantics:** PCM is meaningful only when the corresponding valid is asserted; valid pulses are independent because FIR latency differs from bypass. Capture waveform samples on their own valid pulses, not every system clock and not only when both valids are high. Between valid pulses the data may hold its prior value. No backpressure from graphics. The microphone produces real-time samples and cannot wait for an accelerator; if busy overlaps a new sample, the audio controller must define buffering/drop behavior and increment an error counter. Krishna owns that policy.

**Mode changes:** Apply configuration on a sample boundary and keep the active mode stable during a sample computation. If robot/echo are absent, firmware should not select them; RTL should safely bypass unsupported modes. For a future precise input/output comparison, associate output with its input sample or maintain paired snapshots; baseline separate windows may not be exactly phase aligned.

**Clocks and CDC:** Prefer AXI/control and audio on one common clock if existing BD permits. HDMI pixel clock may be unrelated. AXI `aresetn` is active low; convert and synchronize reset deassertion in each clock domain as appropriate. Do not simply connect single-cycle valid pulses, binary multi-bit counters, mode/config buses, or raw sample buses across unrelated clocks. Use a safe asynchronous FIFO, handshake with stable bundled data, or other proper CDC mechanism. Two-flop synchronizers are appropriate for stable single-bit levels, not arbitrary multi-bit data. If AXI/audio clocks differ, use a proper CDC bridge for coefficient writes and configuration/status; do not assume same-clock registers.

### Proposed register map (latest baseline plan)

32-bit AXI4-Lite data, byte offsets relative to the assigned peripheral base address. Use generated `xparameters.h` base macro; actual name/address must be inspected. Map offsets consistently in RTL and C, honoring byte write strobes as appropriate. These proposed reset values/formats make the previous high-level register list concrete; confirm them before coding.

| Offset | Name | Access / proposed encoding | Reset / note |
|---|---|---|---|
| 0x00 | CONTROL | RW: bit 0 enable, bit 1 mute | 0x0 proposed; disabled or muted playback maps to midpoint PWM, not DC extreme |
| 0x04 | MODE | RW: bits [1:0] | 0 bypass |
| 0x08 | VOLUME | RW: bits [7:0], gain 0–255 | 64 proposed safe starting level; define consistent math with Krishna |
| 0x0C | ECHO_DELAY | RW: bits [12:0], samples | 4000 (250 ms at 16 kHz), optional |
| 0x10 | ECHO_GAIN | RW: bits [15:0], nonnegative Q1.15 | 0x4000 (0.5), optional |
| 0x14 | ROBOT_PHASE_INC | RW: 32-bit unsigned DDS increment | Agree default carrier, optional |
| 0x18 | STATUS | RO: bit 0 busy; bit 1 sticky deadline/overflow error (proposal) | 0 after reset |
| 0x1C | INPUT_LEVEL | RO: bits [15:0] unsigned peak | 0 |
| 0x20 | OUTPUT_LEVEL | RO: bits [15:0] unsigned peak | 0 |
| 0x24 | DEADLINE_MISSES | RO: 32-bit count | 0 |
| 0x28 | COEFF_COMMIT | Optional WO: write bit 0 to request atomic bank swap | Only implement if both agree; otherwise reserved |
| 0x40–0x7C | FIR_COEFF[0..15] | RW: lower 16 bits = signed Q1.15; 4-byte stride | 0x0800 each (16-tap average) proposed |

Minimal required registers: CONTROL, MODE, VOLUME and FIR_COEFF; level/status are useful for UI and debugging. Echo/robot registers can be reserved until effects exist. Upper unused read bits should be defined (e.g. zero). The latest map above uses 0x1C for INPUT_LEVEL and 0x24 for DEADLINE_MISSES; earlier brainstorming maps differed, so do not mix them.

**Coefficient synchronization:** Do not issue `coeff_we` as an unacknowledged pulse when the FIR is busy. Prefer a simple shadow coefficient bank written by AXI, plus commit at an audio sample boundary when the FIR is idle, so all 16 taps change together. Alternatively for baseline, permit loading only with the FIR disabled and quiescent, and explicitly define acceptance/acknowledgement before enabling it again. Do not silently discard writes. Decide whether coefficient registers live in Arnav's wrapper or Krishna's FIR and avoid two inconsistent sources of truth. If using a shadow bank, the register reads show shadow or active bank as documented; expose commit completion if firmware needs to wait. The exact contract depends on Krishna's implementation.

**Volume semantics:** Agree whether 255 is exact unity (e.g. special-case full scale) or use a simple shift-by-8 gain with 255/256 as near unity. The renderer uses level, not volume setting, to show actual signal amplitude. Mute/disable should not imply the mic stops sampling unless explicitly specified; use a safe output midpoint and keep status/graphics available if practical.

## 5. Arnav's execution guide

### Task A — Restore existing Lab 7 infrastructure first

1. Start from a known-good copy of the team's Lab 7 project, including correct part, XDC, block design and generated software platform.
2. Confirm MicroBlaze boots and existing USB keyboard/mouse input works. Confirm HDMI displays a stable known pattern and identify pixel clock, pixel coordinates, active-video, syncs and RGB input to the transmitter.
3. Inventory existing AXI slave modules and register architecture, USB input library, clock wizard and reset IP. Identify whether a new slave is required or an existing slave can be extended safely without colliding with USB/graphics registers.
4. Agree with Krishna on the exact audio clock, reset, ports and register map. Keep a short shared interface file or README; neither side should independently rename signals.
5. Build a minimal stub that produces synthetic PCM and accepts config if audio RTL is not ready. This removes all dependence on Krishna while developing AXI and graphics.

**Done when:** hardware build boots, HDMI works, USB events are visible, and existing lab functionality has not regressed. Record Vivado/Vitis versions and assigned base address.

### Task B — Implement AXI control/status

Reuse the existing correctly working AXI4-Lite slave implementation or a Vivado-generated IP template. AXI address and write data channels are independent; do not create a slave that only works when `AWVALID` and `WVALID` arrive on the same cycle. Preserve ready/valid handshakes, transaction pairing, write responses, read responses and reset behavior. Make the actual register write enable a pulse after both address and data have been accepted. Honor `WSTRB` for partial writes or explicitly document restricted software use and legal behavior.

1. Add minimal control/mode/volume registers; verify reads return expected reset values and writes affect outputs.
2. Add coefficient decode: `offset = 0x40 + 4*i`; pass low 16 bits as signed coefficient. Implement agreed staging/commit or disabled-load semantics.
3. Add read-only status/level registers and optional effect fields. Define reserved-address read/write behavior; do not accidentally alias unrelated registers.
4. Connect the registers to a stub first, then Krishna's audio subsystem. If clocks differ, add the agreed CDC bridge rather than wiring buses directly.
5. Verify read/write transaction timing and backpressure with a testbench or existing AXI verification infrastructure.

**Tests:** reset defaults, readback, address/data skew, partial writes, consecutive writes, B/R backpressure, writes to RO/reserved fields, tap 0/15 addressing, negative coefficient bit pattern, no write pulse on nonaccepted transaction, commit/disabled-load behavior. Keep this test set focused; reuse known-good Lab 7 transport logic.

**Done when:** a C program can set mode, volume and coefficient data and read back/status-check without hangs or unintended writes.

### Task C — Write firmware and USB controls

1. Export the updated hardware platform from Vivado and regenerate/update BSP in Vitis. Inspect `xparameters.h` and existing USB initialization code; do not hardcode guessed physical addresses.
2. Define register offsets and accessors in `audio_driver.h/.c`. Use `Xil_Out32` / `Xil_In32` with the actual base address. Use explicit integer widths and cast signed coefficients through `uint16_t` to preserve the lower bits.
3. Initialize muted/disabled, set safe volume and default mode, program coefficients if needed using agreed protocol, then enable/unmute after hardware is ready.
4. Reuse Lab 7 keyboard/mouse event handling. Start with keyboard shortcuts (1 normal, 2 FIR, 3 robot, 4 echo; +/− volume, M mute), then map mouse clicks to displayed controls if time permits. Disable or hide unsupported modes.
5. Update AXI registers only when controls change. Poll status and levels at UI-friendly rate; never service every audio sample from the CPU. Use UART diagnostics during bring-up, but avoid excessive blocking print output in the normal event loop.
6. Match the active mode label/highlight to the actual selected mode. Prefer one authoritative register over separate inconsistent UI state. If the UI shows a pending configuration, label it correctly.

Illustrative driver fragment (adapt actual base macro and register semantics):

```c
#include <stdint.h>
#include "xil_io.h"
#include "xparameters.h"
/* AUDIO_BASE must be defined from actual generated hardware parameters. */
#define AUDIO_CONTROL       0x00u
#define AUDIO_MODE          0x04u
#define AUDIO_VOLUME        0x08u
#define AUDIO_FIR_COEFF(i)  (0x40u + 4u*(uint32_t)(i))

static inline void audio_set_mode(uintptr_t base, uint32_t mode) {
    Xil_Out32(base + AUDIO_MODE, mode & 3u);
}
static inline void audio_set_volume(uintptr_t base, uint8_t gain) {
    Xil_Out32(base + AUDIO_VOLUME, (uint32_t)gain);
}
static inline void audio_write_coeff(uintptr_t base, unsigned tap, int16_t q15) {
    if (tap < 16u)
        Xil_Out32(base + AUDIO_FIR_COEFF(tap), (uint32_t)(uint16_t)q15);
}
```

This is not a full driver; coefficient writes require the agreed commit or disabled/quiescent programming sequence. Confirm `Xil_Out32` API types against the installed BSP.

**Filter presets:** sixteen equal coefficients of 2048 implement an exact quantized 16-tap moving average (sum 32768). Q1.15 represents −1 exactly and +1 only approximately (`0x7FFF`); use bypass for true identity if desired. A high-pass preset can be constructed as identity minus the moving average: coefficient 0 = 30720, remaining 15 = −2048 (sum zero). These are simple test presets; actual frequency-response optimization comes later. A four-tap moving average uses 8192 in four active taps, zero in other taps if the wrapper is 16 taps. A preset is not an advanced filter-quality claim.

**Done when:** USB controls change real hardware mode/gain, status is readable, and firmware can switch filter presets without corrupting in-flight computation.

### Task D — Waveform storage (`waveform_buffer.sv`)

Store 256 signed 16-bit PCM samples for each waveform. Instantiate one reusable buffer for raw input and another for processed output. Use only the corresponding valid pulse to accept samples. At 16 kHz, each 256-sample window spans 16 ms; optionally decimate for a wider view later. Raw storage for both channels is 1 KiB; double-buffering doubles it. Do not reset every BRAM word in an RTL for-loop if that prevents BRAM inference. Instead reset pointers/valid flags and display zero/blank until a buffer is initialized.

**Preferred robust baseline architecture: ping-pong snapshot.**

- Audio clock fills a bank using a sample write pointer. On 256 accepted samples, mark that bank complete and transfer bank ownership via a safe request/acknowledgment handshake to the video domain.
- Video clock changes the displayed bank only at frame boundary/blanking and acknowledges the release of the previously displayed bank. Keep the displayed bank read-only for the entire frame.
- Audio logic must not overwrite a bank owned by the renderer. If both banks are occupied, skip display samples until a bank is available; **never stall actual audio**. Independent input/output buffers can have slightly different snapshot times. Optionally pair their snapshots later.
- Use true dual-port/dual-clock BRAM inference supported by your tools or an appropriate Block Memory Generator configuration. Check inferred memory in synthesis. Use a stable bank-ID handshake or equivalent CDC; synchronizing raw sample buses with two flops is not safe.

A simpler same-clock circular buffer can be used for initial testing if all signals actually share a clock; for separate clocks use proper CDC and avoid undefined concurrent same-address read/write behavior. Do not claim a live rolling snapshot is coherent unless the design ensures it.

**Suggested interface shape:** `audio_clk`, `audio_reset`, `sample_in[15:0]`, `sample_valid`, `pixel_clk`, `pixel_reset`, `frame_start`/blanking, `rd_addr[7:0]`, `rd_data[15:0]`, `snapshot_valid`. Exact signal names and memory latency depend on Lab 7.

**Tests:** valid gaps, reset, 256-sample rollover, bank switching, display freeze/read stability, no write to display-owned bank, asynchronous clocks, missing acknowledgment, and dropped visualization samples not affecting audio. Simulate both clocks if implementing dual-clock snapshot.

**Done when:** both sample buffers capture only valid samples and supply coherent known data to the renderer on the board or in simulation.

### Task E — Render waveforms (`waveform_renderer.sv`)

Use existing pixel coordinates and two rectangular plot regions. For an easy initial design, choose each plot width as 256 pixels so `index = pixel_x - plot_x0`, avoiding general division. If the desired width differs, use fixed constant scaling or simple integer mapping to sample index 0..255. Make sure addresses outside the plot are safe. Map signed PCM to vertical position:

```text
sample_y = plot_center_y - arithmetic_shift_right(signed_sample, SCALE_SHIFT)
wave_on  = inside_plot AND abs(pixel_y - sample_y) <= line_thickness
```

Choose `SCALE_SHIFT` based on plot height; e.g. `>>> 9` yields roughly ±64 pixels for full-scale 16-bit PCM, so use a taller plot or `>>> 10` for ±32. Use sufficiently wide signed intermediate values, clip to plot bounds, and avoid unsigned subtraction wrap. Start with points/thick pixels; connecting adjacent samples for continuous traces is optional.

Synchronous BRAM read introduces at least one cycle of latency. Delay the matching pixel coordinates, region flags, and any required active-video/sync timing consistently, or prefetch using the pixel pipeline. Do not blindly delay RGB alone and leave timing misaligned. Verify actual memory and HDMI pipeline latency in simulation. Avoid reading a sample from the audio clock domain directly per pixel.

Test using a synthetic ROM sine, ramp, constant and extreme PCM values; do not wait for the microphone/FIR. A screenshot-style target is two labeled plots, top raw input and bottom filtered output, with selected effect and level at the bottom. No framebuffer or full-screen particle animation required.

**Done when:** HDMI shows stable expected waveforms from test samples, then live waveforms from the real audio taps.

### Task F — Level detector (`audio_level.sv`)

Calculate peak magnitude on valid samples over a short interval, e.g. 256 samples (~16 ms). Handle `-32768` correctly by widening before absolute value or using unsigned magnitude. Accumulate the max and publish a held value when the window completes; include the last sample when computing the max. An optional slower release/decay can make the display smoother. Use coherent snapshots to video clock and AXI clock if different. A simple bar is `filled_segments = level >> 10` for 32 segments, clamped to 32. This is a linear peak meter, not calibrated dB or RMS.

**Tests:** zero, positive/negative equal magnitudes, full-scale negative, peak on last sample, valid gaps, reset and window rollover.

### Task G — UI and composition (`ui_renderer.sv`, `graphics_top.sv`)

Reuse font ROM/color mapping from Lab 7 where available. Render a static background and text, waveform panels, labels, selected mode highlighted, and a level meter. Use rectangle comparisons and a small set of colors; avoid a large graphics memory allocation. Composite RGB with explicit priority (background → panels/grid → waveforms → labels/buttons → cursor if already supported). Use `active_video` to blank outside active region and preserve existing video timing pipeline. Synchronize selected mode, level and cursor position safely if crossing clock domains.

Suggested screen layout (adapt resolution):

```text
+-----------------------------------------------------+
| VOICELAB                             16 kHz MONO    |
| INPUT (RAW PCM)                                     |
|     ~~~~~~  live waveform  ~~~~~~                   |
| PROCESSED OUTPUT                                    |
|     ~~~~~~  live waveform  ~~~~~~                   |
| [NORMAL] [FIR] [ROBOT*] [ECHO*]                     |
| AUDIO LEVEL [########--------]     MUTE / STATUS     |
+-----------------------------------------------------+
* Only display/select optional modes when implemented.
```

Mouse controls can reuse Lab 7 cursor/event code. Keyboard controls are acceptable for the first working build. Keep visual state updated by firmware/configuration; do not implement a separate redundant DSP controller inside graphics.

**Done when:** both waveforms, selected mode and level appear correctly on HDMI, mode changes via USB, and graphics does not affect audio timing.

## 6. Krishna's subsystem details Arnav should understand (do not reimplement)

- The PE calculates `psum_out = psum_in + a_in*b_in` in a registered stage when `valid_in` is asserted. `valid_out` advances with the result; it distinguishes a new result from an old held register value. Actual array implementation may differ; inspect the provided code. Valid-only stages cannot stall unless explicitly implemented.
- Recommended folded FIR: newest sample plus previous 15 form a history vector; four PEs compute four tap groups, accumulating at full precision. Launch after history update, hold operands stable until the group result, then save the sum and advance. Scale final signed accumulator with `>>> 15` and saturate to −32768..32767. No truncation between groups. A 16-tap computation at 16 kHz has 6,250 cycles available at 100 MHz; measure actual latency.
- PDM baseline: count 1s in 125 valid bits and compute `(2*ones - 125)*256` with widened signed arithmetic; include the final bit in the count. This is a simple boxcar decimator, useful for bring-up but not adequate evidence of high-fidelity anti-alias filtering. PDM capture edge and clock verified against board documentation by Krishna.
- PWM baseline: convert signed PCM to offset-binary duty, latch duty at PWM boundary, compare against 10-bit counter. Silence/mute should target midpoint. Test 440 Hz tone before microphone. No need for external DAC in baseline.
- Optional robot: square-wave ring modulation using phase accumulator, handle negative full scale with widening/saturation. Optional echo: circular BRAM, delayed address, synchronous read latency, valid history tracking, mix with attenuation and saturate.
- `audio_pipeline` selects the effect, aligns output-valid timing, applies volume and publishes raw/processed PCM taps. Arnav should treat this block as a black box with the agreed interface.

## 7. Integration and verification sequence

1. **Freeze interfaces**: both developers sign off on signal names, clock domains, mode codes, register map and coefficient write policy. Check generated IP port names, XDC and reset conventions.
2. **Independent build**: Krishna verifies FIR with impulse and random signed vectors and tests physical PWM/mic. Arnav restores Lab 7 and verifies AXI + firmware + graphics using synthetic PCM. Use a temporary source-select mux or test-only wrapper; do not accidentally leave synthetic data selected for demo.
3. **Integrate control first**: check mode/volume readback and coefficient programming using a stub or actual FIR. Ensure hardware export and firmware match. Confirm safe audio startup/mute.
4. **Integrate sample taps**: connect raw/processed signed PCM and respective valid pulses, level outputs and mode. Check CDC boundaries and reset behavior. Verify graphics works while firmware runs and audio is unaffected.
5. **Physical end-to-end**: test normal voice, FIR mode and a known tone; confirm visible waveform change and audible filtering. Add optional robot/echo only once mandatory path works.
6. **Regression**: repeated power/reset cycles, continuous operation, USB mode/volume changes, coefficients, no obvious clicks/overflows, no observed sample deadline misses, stable HDMI. Record timing and utilization reports and actual audio sample rate. Check timing constraints for all clocks and CDC; do not call negative slack or unconstrained paths a pass.
7. **Freeze**: save Git tag/commit (e.g. `baseline-v1`), bitstream, XSA, matching ELF and demo notes; keep backup known-good build. Record a short backup demonstration if allowed. Document any missing optional features accurately.

### Targeted test ownership

| Test | Owner |
|---|---|
| `tb_fir_pe.sv`, `tb_systolic_array.sv` | Krishna; already tested per report, keep existing tests |
| `tb_fir_top.sv` | Krishna; impulse, negative/random, history order, saturation, reset and valid |
| `tb_pdm_decimator.sv`, `tb_audio_pwm.sv`, `tb_audio_pipeline.sv` | Krishna |
| `tb_echo_effect.sv` | Krishna if echo added |
| `tb_audio_axi.sv` | Arnav; use existing transaction tests/template |
| `tb_waveform_buffer.sv` / small graphics testbench | Arnav; CDC, snapshot, read latency, pixel placement |
| `audio_level` directed checks | Arnav; can be combined into graphics testbench |
| Board integration | Both |

## 8. Sprint order and completion criteria

The initial 36-hour plan was defined December 5; exact remaining hours depend on current progress. Treat this as an aggressive relative schedule rather than a guarantee. If starting from the original Dec 5 3:20 PM anchor, 36 hours ends Dec 7 at 3:20 AM; aim to freeze Sunday evening Dec 6, allowing sleep and debug time. Do not restart the clock each time a new handoff is generated.

| Elapsed sprint time | Krishna | Arnav |
|---|---|---|
| 0–1 h | Shared interfaces | Shared interfaces, Lab 7 inventory |
| 1–7 h | Standalone FIR wrapper and tests | Restore Lab 7, AXI registers, hardware smoke test |
| 7–14 h | PWM, PDM, PCM passthrough | Firmware driver and USB controls; graphics with synthetic data |
| 14–20 h | Rest / planned synthesis | Rest / planned synthesis |
| 20–24 h | Audio pipeline and status | Waveform buffers, UI, level meter |
| 24–29 h | Joint integration and hardware tests | Joint integration and hardware tests |
| 29–32 h | Optional robot/echo only if stable | Remaining firmware/graphics fixes |
| 32–36 h | Regression and freeze | Regression and freeze |

**Arnav's must-pass checklist:**
- [ ] Known-good Lab 7 design boots; USB input and HDMI timing work.
- [ ] Agreed AXI map implemented; no read/write hangs; mode/volume readable and writable.
- [ ] FIR coefficient programming protocol verified with Krishna.
- [ ] C driver built against matching generated platform and USB controls work.
- [ ] Both waveform buffers capture valid samples and safe video snapshots.
- [ ] Input/output waveform renderer and level bar work with synthetic data.
- [ ] Real audio taps connected; UI mode agrees with audio mode.
- [ ] On-board normal and FIR modes work with real mic, playback and HDMI.
- [ ] Timing/CDC checked, no observed deadline misses; baseline bitstream and ELF saved.

**Cut scope in this order if behind:** particles (already deferred), SD/DDR3/advanced algorithms (already deferred), optional robot/echo, mouse click polish (use keyboard), extra labels/presets. Preserve live audio, working systolic FIR, control and basic waveform display. If microphone hardware cannot be debugged in time, a prerecorded/synthetic PCM stream is a fallback demo of the DSP and graphics, not a complete live-audio baseline; clearly disclose it.

## 9. Post-baseline roadmap — context only

After the stable baseline, the TA's priorities are cleaner audio, higher sampling rates, advanced accelerator algorithms, DDR3 and enhanced visuals. Target a feature freeze around Dec 9, regression Dec 10, demo Dec 11; avoid starting major new subsystems late. Choose one or two advanced features well rather than all of them superficially.

- Audio quality: replace boxcar decimation with a properly designed CIC + compensation/anti-alias FIR chain, investigate 48 kHz. Example candidate is 3.072 MHz PDM → decimate by 16 → 192 kHz → FIR decimate by 4 → 48 kHz; clock generation, mic range, response and filter order must be validated. Onboard PWM analog bandwidth limits full-bandwidth audio, so consider I2S DAC only if obtainable quickly and beneficial. Recompute coefficients/delays for the new rate.
- Reusable accelerator: possible selected-bin DFT (real/imaginary dot products, spectrum graphics), LMS adaptive filter (requires suitable reference; digitally injected interference is a controlled demo), autocorrelation pitch detection, and advanced reverb/compression. Full Auto-Tune is high risk. Research published FPGA DSP architectures; cite any borrowed ideas/code. No need to implement every algorithm.
- DDR3: use for recording/playback, long delay lines or other large data, retain BRAM scratchpads/FIFOs. Urbana has 1-Gbit (128 MiB) DDR3; the provided ECE 385 DDR3 RTL guide describes Vivado MIG native UI, 128-bit bursts of eight 16-bit words carried as two 64-bit beats in the example configuration, word-aligned burst addresses and command/write/read handshakes. Bring up MIG example and calibration before custom controller, handle CDC and backpressure. Verify actual configuration and documentation before code. Do not connect DDR3 directly into each PE's immediate operand path. SD is later persistent storage only if compatible drivers/resources exist.
- Graphics: add 16–32 amplitude-reactive particles once baseline graphics are stable, then drive color/velocity/emission from real spectral data. Frame-update state and pixel render pipeline should be separate. This is a visual enhancement, not mandatory audio functionality.
- Performance/report: actual sample rate, FIR latency, deadline misses, LUT/FF/DSP/BRAM utilization, WNS, audio quality/response, DDR3 capacity and throughput if added, graphics performance. Report only measured results and distinguish planned features from completed ones.

## 10. Inputs Arnav should provide to his AI next

To generate useful, compatible RTL and C rather than generic guesses, upload or paste the following in order:

1. Existing Lab 7 project hierarchy, top-level wrapper, block design diagram or Tcl, XDC and clock/reset configuration.
2. Existing working AXI slave source/register decode and MicroBlaze application, plus generated `xparameters.h` relevant defines and existing USB handlers.
3. Existing HDMI timing/color mapper/font RTL and video coordinate signal definitions, including memory/pixel pipeline latency.
4. Krishna's final audio/FIR port contract (and actual `fir_top` / `audio_pipeline` source or stubs). Existing `fir_pe.sv` and `systolic_array.sv` only if reviewing interface/integration.
5. Actual Vivado/Vitis versions, observed build errors or simulation waveforms as they occur. Remove credentials or unrelated personal data.

### Suggested first message to Arnav's AI

> Read this VoiceLab handoff as the project specification. I own the Lab 7 reuse, AXI-Lite registers, MicroBlaze firmware/USB controls, waveform buffering/rendering and baseline HDMI UI. Krishna owns the audio/DSP path; the PE and 1D MAC array are already tested per his report. Our first priority is a physical working baseline, not DDR3, particles or advanced DSP. Inspect my actual Lab 7 files before proposing edits, then help me implement and test each task in dependency order. Start by identifying the reusable AXI and HDMI infrastructure, the exact clocks and reset polarity, and any interface decisions I must confirm with Krishna. Make changes incrementally and explain test criteria. Do not invent board pins, AXI addresses or existing module ports.

## 11. Reference material and assumptions

- Team's revised VoiceLab proposal and subsequent planning conversation are the basis for this handoff. Latest decisions supersede older schedules/maps: particle engine is deferred; FIR PE and array are now reported implemented/tested; robot/echo are optional baseline.
- Urbana board reference manual: https://www.realdigital.org/doc/496fed57c6b275735fe24c85de5718c2 ; board page: https://www.realdigital.org/hardware/urbana ; use the actual Lab 7 materials and XDC as the integration source of truth.
- ECE 385 handout supplied in the prior chat: `Urbana Board DDR3 in RTL designs(1).pdf` (not required for baseline; share it with Arnav if needed for later MIG integration).
- The actual RTL, Lab 7 project, board connections, available FPGA resources, current work status beyond the two tested files, current sprint time and hardware platform have not been inspected. Proposed formats, register defaults, extra commit register, waveform CDC architecture and division of labor are engineering recommendations to confirm, not established repository facts. No code here has been compiled or tested against the team's project. This document deliberately excludes unneeded advanced implementations so Arnav can finish the baseline efficiently.
