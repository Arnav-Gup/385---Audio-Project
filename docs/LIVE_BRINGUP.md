# Integrated VoiceLab baseline

This target combines Krishna's `audio_pipeline` and FIR source with Arnav's
AXI registers, MicroBlaze application and HDMI graphics. The project uses
Vivado/Vitis 2022.2, Urbana `xc7s50csga324-1`, and a shared BD-generated
100 MHz audio/AXI clock. Work in this repository, not the old Lab 7 project.

## Build and open

From the repository root in PowerShell:

```powershell
& ./scripts/build_all_live.ps1 -VivadoBin 'D:/Vivado/2022.2/bin' -VitisBin 'D:/Vitis/2022.2/bin'
```

This regenerates `vivado_live/voicelab.xpr`, runs 16 RTL benches, implements
the live top, checks setup/hold timing, builds firmware against its XSA,
and verifies that the exported XSA contains the exact delivered bitstream.
It also checks that the Vitis sources and ELF match the repository and
records SHA-256 hashes in `build/live/manifest.json`. Python 3 is required
for the final package verification. Generated Vivado/Vitis workspaces are
local; reproduce them with the scripts after pulling the repository.

The generated project's top is **voicelab_live_top**, with
**DEBUG_SYNTHETIC=0**. Its active pin constraints are
`voicelab_debug.xdc` (clock/reset/UART/HDMI pins) and
`urbana_audio_template.xdc` (live microphone/audio pins). Do not add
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
   configuration and downloads/runs the ELF. The script has not been
   exercised against a physical board in this workspace; the manual route
   is Program Device with the BIT in Vivado, then launch the matching ELF
   on `microblaze_0` in Vitis. Programming the BIT alone does not install
   the UART application into MicroBlaze memory.
4. Open the board UART at **115200 baud, 8 data bits, no parity, 1 stop bit**.
   Firmware starts disabled and muted. Press **E**, speak near the onboard
   microphone, then **S**. Bypass is the startup mode, volume is 128/255.
5. Check that input and output level values react to speech, audio is heard
   in both channels, and HDMI shows LIVE AUDIO with two moving waveforms.
   The microphone startup discard is 20 ms; each 256-sample trace covers
   16 ms. A monitor/frame update adds display latency independently of audio.

| Key | Action |
|---|---|
| E / D | Enable and unmute / disable |
| 1 / 2 | Normal bypass / systolic FIR |
| + / - | Increase / decrease volume |
| M | Toggle mute |
| L / H | Load 16-tap moving-average / high-pass coefficients safely |
| S | Print control, mode, volume, input/output level, missed deadlines |

Verify mute, volume, bypass/FIR, both presets, disable/re-enable and BTN0
reset. The deadline count should remain zero. Preset writes briefly disable
and mute the pipeline, wait for FIR idle, load all 16 taps, then restore the
prior control state. The FIR maintains its history during bypass. The same
mono PWM signal feeds left and right outputs.

Both playback modes use a three-stage CIC to convert 2 MHz PDM to 80 kHz
PCM, followed by a low-pass FIR and 5:1 decimation to 16 kHz.
The UART volume acts before the headphone DC blocker and bounded
playback gain. The PCM fed to the HDMI waveforms and level meters is taken
upstream of that headphone stage. Fractional PWM carries fine duty updates
across periods to reduce rounding error. Start with bypass and lower the UART
volume if louder speech sounds raspy.

The controls currently use UART. `usb_input.c` decodes keyboard reports,
but USB host enumeration/controller integration remains pending because the
USB host stack was not supplied. Do not expect a USB keyboard alone to
control this build.

## Verification scope and troubleshooting

Sixteen self-checking RTL tests cover individual units and the joint
AXI-to-audio-to-graphics boundary. The system bench models PDM pin timing,
programs signed FIR coefficients over AXI, changes mode during a sample,
checks gain/mute and rejected unsafe coefficient writes, compares output
samples to an independent arithmetic reference, and renders both snapshot
traces. Simulation does not verify analog sound quality or the physical
board. See `STATUS.md` for measured timing and outstanding acceptance.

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
