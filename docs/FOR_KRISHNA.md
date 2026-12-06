# Arnav-to-Krishna integration note

Arnav's new Vivado 2022.2 workspace implements the handoff control/graphics side. Your audio RTL has not been replaced. Please send the actual FIR and audio modules plus their testbenches when ready.

Use the complete details in `INTERFACE_CONTRACT.md`. The key integration points are:

1. Audio runs on the **BD-generated** `audio_clk` at 100 MHz, with `reset = !audio_resetn`.
2. Raw/processed taps are signed 16-bit PCM with separate one-cycle valid pulses; visualization never backpressures audio.
3. Modes 0=bypass and 1=FIR. Volume 255 is exact unity, 0 is silence; mute/disable must produce midpoint PWM.
4. `enable=0` stops new FIR jobs and permits existing jobs to drain; `busy` stays asserted until drained. Mic acquisition should continue.
5. With enable=0 and busy=0, each coeff_we pulse MUST update coeff_addr/coeff_data. There is no commit/shadow bank. Coefficient readback on AXI is a local mirror, not a return path from your FIR.
6. Firmware loads all 16 Q1.15 taps at startup and on preset changes. Tap 0 is newest. Reset default is 0x0800 per tap. No coefficient pulses are emitted merely by resetting the AXI registers.
7. Publish a reset-cleared deadline_misses count. Audio remains responsible for sample-boundary mode changes, gain/saturation, output-valid alignment and missed-sample handling.

If these differ from your current implementation, adapt the boundary once and update the shared contract and tests together. The immediate goal is normal voice + FIR + both HDMI waveforms. The current synthetic debug build only proves Arnav's independent control/graphics work.
