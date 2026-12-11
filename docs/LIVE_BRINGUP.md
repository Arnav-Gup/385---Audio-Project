# Integrated VoiceLab baseline

This target combines Krishna's `audio_pipeline` and FIR source with Arnav's
AXI registers, MicroBlaze application, HDMI graphics, and USB keyboard host. The project uses
Vivado/Vitis 2022.2, Urbana `xc7s50csga324-1`, and a shared BD-generated
100 MHz audio/AXI clock. Work in this repository, not the old Lab 7 project.
The DDR3/40 kHz variant uses the separate sequence in
[DDR clips](DDR_CLIPS.md); rates, effect delays and artifact paths differ from
the BRAM/16 kHz target described below.

## Build and open

From the repository root in PowerShell:

```powershell
& ./scripts/build_all_live.ps1 -VivadoBin 'D:/Vivado/2022.2/bin' -VitisBin 'D:/Vitis/2022.2/bin'
```

This regenerates `vivado_live/voicelab.xpr`, runs 20 RTL benches, implements
the live top, checks setup/hold timing, builds firmware against its XSA,
and verifies that the exported XSA contains the exact delivered bitstream.
It also checks that the Vitis sources and ELF match the repository and
records SHA-256 hashes in `build/live/manifest.json`. Python 3 is required
for the final package verification. Generated Vivado/Vitis workspaces are
local; reproduce them with the scripts after pulling the repository.

Open `vivado_live/voicelab.xpr` in Vivado. In Vitis 2022.2, select
`vitis_workspace_live` as the workspace and look for `voicelab_platform`
and `voicelab_app`. The platform runs the standalone domain on
`microblaze_0`. For a shorter Windows path, both Vitis Tcl scripts accept
the workspace directory after the XSA path. Pass the same workspace path
to `python scripts/package_live.py` when using this option.

The generated project's top is **voicelab_live_top**, with
**DEBUG_SYNTHETIC=0**. Its active pin constraints are
`voicelab_debug.xdc` (clock/reset/UART/HDMI pins),
`urbana_audio_template.xdc` (live microphone/audio pins), and
`urbana_usb_host.xdc` (MAX3421E SPI and reset pins). Do not add
`urbana_audio.xdc`; that belongs to the separate standalone audio top.

The final matching programming files are:

| File | Purpose |
|---|---|
| `build/live/voicelab_live.bit` | Complete live FPGA configuration |
| `build/live/voicelab_live.xsa` | Matching implemented hardware export and embedded BIT |
| `build/live/voicelab_live.elf` | Matching MicroBlaze application |
| `build/live/timing.rpt`, `cdc.rpt`, `drc.rpt`, `utilization.rpt` | Actual implementation reports |

For firmware-only edits, preserve the implemented project and run:

```powershell
& 'D:/Vitis/2022.2/bin/xsct.bat' scripts/update_vitis.tcl build/live/voicelab_live.xsa
python scripts/package_live.py
```

The refresh script updates both the hardware platform and copied C/header
sources before rebuilding. Rebuild the hardware if RTL or constraints change.

## Program and exercise

1. Connect the powered Urbana via its programming/UART USB connection,
   HDMI monitor, and wired headphones or powered speakers. Start the
   external playback volume low. This build uses the onboard microphone
   and PWM audio circuit.
2. Open Vivado Hardware Manager and connect to the local hardware server.
   Alternatively check the connection with
   `vivado -mode batch -source scripts/check_board.tcl`.
3. With only the intended Urbana connected, run
   `xsct scripts/program_live.tcl`. This loads the BIT into volatile FPGA
   configuration and downloads/runs the ELF. You can also use Program
   Device with the BIT in Vivado, then launch the matching ELF
   on `microblaze_0` in Vitis. Programming the BIT alone does not install
   the UART application into MicroBlaze memory.
4. Connect a wired USB HID boot keyboard directly to the Urbana **USB-A
   host port**. Open the board UART at **115200 baud, 8 data bits, no parity,
   1 stop bit** to see `USB host ready` and `USB keyboard connected` when the
   firmware starts and the keyboard enumerates. Direct full-speed and
   low-speed boot keyboards are supported. Use a plain keyboard for the
   first check, since hubs and devices that require HID report protocol
   are outside this baseline.
5. Firmware starts disabled and muted in Normal mode at volume 128/255.
   Press **E** on the board keyboard to enable playback. From the Vitis
   Serial Terminal, enter **E** in the text box and click **Send**. Speak
   near the onboard microphone and send **S** over UART to see the levels.
6. Check that you hear audio in both channels and that HDMI shows **LIVE
   AUDIO**. The blue input trace shows signed PCM after PDM decimation.
   The green output trace shows the signed PCM after mode selection,
   gain, and mute, before headphone-specific conditioning and PWM. Each trace covers 256 samples, or
   16 ms at 16 kHz, or 6.4 ms at 40 kHz. The two displays capture independently, so compare
   shape and amplitude rather than assuming matching sample indices.
   The rings follow input and output peak magnitude, the green bar shows
   output peak, and the blue bar shows volume. The active mode and
   playback state should update when commands reach the board.

| Key | Action |
|---|---|
| E / D | Enable and unmute / disable |
| 1 | Clear FIR/Robot/Echo, Clean, LMS, compression, and reverb; keep enable, mute, volume, speed, and noise as-is |
| 2 / 6 / 7 | Toggle FIR / Robot / Echo independently; effects stack in that order |
| [ / ] | Slower / faster saved-clip playback (0.50x..2.00x, 0.25x steps) |
| + / - | Increase / decrease volume |
| M | Toggle mute |
| C | Toggle optional Clean conditioning (defaults off); HDMI footer shows `C CLEAN ON/OFF` |
| V | Toggle dynamic range compression, off at reset |
| T | Toggle Schroeder reverb, off at reset |
| N / A (DDR target only) | Toggle demo noise / LMS cancellation; both reset off, A needs N |
| L / H | Load 16-tap moving-average / high-pass coefficients safely |
| S (UART only) | Print controls, effect mask, actual clip rate, volume, Clean/noise/LMS/compression/reverb, levels, and missed deadlines |
| U (UART only) | Print USB controller, enumeration and receive FIFO status |

## DDR LMS demo A/B

This check applies only to the 40 kHz DDR bitstream. Start with the board
disabled, set volume conservatively, select **1** (Normal), then press **E**.
Press **N** and confirm HDMI reports `N ON A OFF`; this is the injected-noise
bypass. Press **A** and confirm `N ON A ON`, then compare the sound and HDMI
input/output waveforms. Press **A** again to return to the same noisy bypass.
With N off and A on, the path bypasses LMS and HDMI reports `A NO REF`. Press
**S** over UART and confirm the corresponding `noise=` and `lms=` control bits
and `missed=0`. The deterministic reference tests the LMS RTL; it is not
microphone-noise measurement or a prediction of acoustic improvement. Normal
16 kHz builds hide and mask these two controls.

FIR, Robot, and Echo can be enabled together with keys 2, 6, and 7; the
pipeline applies them in that order after the optional Clean/LMS stages, then
T controls Schroeder reverb before compression and volume/mute. Key 1 clears
those effects plus Clean/LMS/compression/reverb. Playback rate applies
only to saved clips and uses sample repeat/skip (pitch changes); live PCM stays
at the board sample rate. Robot changes its square-wave polarity every 80
accepted PCM samples at 16 kHz or 200 at 40 kHz (5 ms per half-cycle at either
rate). Echo adds one
half-amplitude repeat delayed by 4,000 samples at 16 kHz or 10,000 at 40 kHz
(250 ms). Clips return to the live microphone after their
recorded sample count; leave at least a quarter-second of quiet at the end
of a phrase to hear the Echo repeat before live audio returns. Echo history
clears at replay start, source changes, disable/re-enable, and when entering
Echo mode. Source tags follow Clean's three-cycle latency so the first decoded
clip sample reaches the Echo reset with its matching PCM word.

## Clean A/B check

Clean is off after reset. Keep the same clip, mode, speaker level, and volume,
then press **C** once to enable it and again to bypass it. The footer retains
the `C CLEAN ON/OFF` indicator during playback. Compare the same spoken clip
in these four combinations: **1 + Clean off**, **1 + Clean on**, **2 + Clean
off**, and **2 + Clean on**. Keep the `S` status output's volume unchanged so
the comparison is not biased by gain. Listen for low-frequency rumble and
treble softening; this filter is an initial experiment and its physical effect
has not been characterized by simulation.

The current A/B filter removes slow DC/rumble with a roughly 81 Hz high-pass
at 16 kHz or roughly 100 Hz at 40 kHz, and gently rolls off the upper end
(approximately -6 dB at Nyquist). If it
sounds less clear, toggle it back off; do not expect it to remove hiss that is
already present after the digital PCM tap or downstream in the analog output.

## Volatile clip-library board smoke test

The BRAM live target has three volatile mono slots, each up to 4.00 seconds at
16 kHz. Each 16-bit microphone sample is stored as one 8-bit G.711 μ-law
code (64,000 bytes per full slot); playback expands it to signed 16-bit PCM
and sends it through the selected Normal/FIR, gain, mute and PWM path. The
live microphone remains 16-bit. Reset clears the slot metadata, so clips do
not survive a board reset or power cycle.

1. After programming the matching BIT and ELF, check that the HDMI library
   shows three empty rows. The application starts disabled and muted. Press
   **E** first to enable and unmute. **P** also enables the pipeline when a
   valid clip is selected, but preserves the mute bit; at initial startup a
   direct **P** therefore remains silent until **E** or **M** clears mute.
2. Speak near the microphone and press **R** to record. The firmware chooses
   the lowest empty slot automatically. Speak for a few seconds, then press
   **R** again to stop. The row should show its duration and remain saved when
   you change slots or modes. Recording captures the microphone independently
   of mute and Normal/FIR selection.
3. Use **3**, **4**, or **5** to select library slot 1, 2, or 3. Press **P**
   to replay the selected clip from its beginning. The title should read
   **CLIP PLAYBACK**, the active row stays highlighted, and the input and
   output traces show the stored PCM source and processed FIR/gain output.
   Playback stops at the clip's stored sample count. Select **2** before
   pressing **P** to hear the saved clip through the FIR; **1** selects bypass.
4. Record a second short clip with **R** and check that the next empty slot is
   used. Press **X** with a stopped clip selected to delete it; its row should
   become empty. A full library never overwrites a saved clip: delete one
   first, then **R** uses the newly free lowest slot. **S** in the UART menu
   reports occupancy, recording/playback state and active duration.
5. Hold **R** for four seconds to check automatic stop at **4.00 s**. Confirm
   there are no audio deadline misses, the other slots remain unchanged, and
   the clip replays through both Normal and FIR modes.

Use **E**/**D** and **M** as normal after testing: **P** enables the audio
pipeline but does not override an explicit mute. The UI and keys 3–5 are
locked to the active row while recording or playing. Clip compression is
lossy, so a replay can sound slightly different from the live microphone.
This is a board smoke-test procedure, not a report that the new clip feature
has already been tested physically.

Verify mute, volume, bypass/FIR, both presets, disable/re-enable and BTN0
reset. The deadline count should remain zero. Preset writes briefly disable
and mute the pipeline, wait for FIR idle, load all 16 taps, then restore the
prior control state. The FIR maintains its history during bypass. The same
mono PWM signal feeds left and right outputs.

Both live targets use a three-stage CIC to convert 2 MHz PDM to 80 kHz PCM,
followed by a low-pass FIR and either 5:1 decimation to 16 kHz (BRAM target)
or 2:1 decimation to 40 kHz (DDR target).
The UART volume acts before the headphone DC blocker and bounded
playback gain. The PCM fed to the HDMI waveforms and level meters is taken
upstream of that headphone stage. Fractional PWM carries fine duty updates
across periods to reduce rounding error. Start with bypass and lower the UART
volume if louder speech sounds raspy.

The keyboard can also be unplugged and reattached. Confirm the UART
connection messages and use **1**, **2**, **M**, and **+/−** on the board
keyboard while watching HDMI. The host uses AXI GPIO to talk SPI to the
Urbana's MAX3421E. The MicroBlaze decodes boot reports and issues the same
commands as UART. Key repeats require releasing and pressing the key again.
The combined baseline was reported working on the Urbana on December 8,
2026. See [VoiceLab progress](STATUS.md) for the USB bring-up changes.

## Check the FIR response

Play a steady **1 kHz sine** from a phone or speaker next to the Urbana mic.
With playback enabled and volume fixed, select **1** and note the relative
input and output levels. Press **L** to load the 16-tap moving average and
**2** to enable FIR. The input should remain present while the output gets
much smaller. Then press **H** to load the complementary high-pass preset.
The output tone should increase again. Compare using the same source
placement and volume. **L/H** changes coefficients, and **2** selects FIR.

At precisely 16 kHz, a 16-sample window contains one period of a 1 kHz
sine. The equal taps cancel the tone and retain DC. The complementary
preset subtracts that average from the newest sample, so it preserves the
1 kHz component and rejects DC. The audio jack is AC-coupled, so check DC
digitally using `tb_fir_top`. That bench drives a constant offset and a
1 kHz sample sequence and verifies both presets sample by sample. A
physical microphone or speaker can add noise and other frequencies, so
the board listening test checks a strong reduction rather than exact zero.

## Verification scope and troubleshooting

Self-checking RTL tests cover individual units and the joint
AXI-to-audio-to-graphics boundary. The system bench models PDM pin timing,
programs signed FIR coefficients over AXI, changes mode during a sample,
checks gain/mute and rejected unsafe coefficient writes, compares output
samples to an independent arithmetic reference, and renders both snapshot
traces. Simulation does not verify analog sound quality or the physical
board. See `STATUS.md` for measured timing and outstanding acceptance.

The focused USB host C test emulates the MAX3421E SPI registers and checks
full-speed and low-speed enumeration, report dispatch, held keys, and
reconnection. It can be built from the repository root with host GCC:

```powershell
gcc -std=c11 -Wall -Wextra -Werror -Itests/usb_host_mock -Itests -Ifirmware firmware/usb_host.c firmware/usb_input.c tests/test_usb_host.c -o build/test_usb_host.exe
& .\build\test_usb_host.exe
```

If HDMI has waves but headphones are silent, check E/M/volume, normal mode
with 1, the audio jack and external speaker volume. If input level stays
zero, inspect MIC_CLK (2 MHz) and MIC_DATA before changing FIR logic. If
UART is silent, check the matching ELF was downloaded and running, the COM
port and baud rate. A board reset may require rerunning/downloading the ELF.
If the banner says DEBUG SYNTHETIC, program the live BIT and matching ELF.

The microphone edge follows the Urbana schematic's grounded SELECT and
TDK T3902 DS-000357 rev 1.0: SELECT low selects DATA1, driven after falling
CLK; the pipeline samples in the low phase after two synchronization stages.
The modeled 50 ns data enable and 20 ms startup come from the same document.
Sources: [Urbana schematic, microphone/audio page](https://www.realdigital.org/downloads/064514e67fbab05a00650ce69af02486.pdf),
[TDK T3902 datasheet, pages 6 and 10](https://d17t6iyxenbwp1.cloudfront.net/s3fs-public/2026-03/DS-000357-T3902-v1.0.pdf).
