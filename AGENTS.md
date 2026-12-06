# VoiceLab workspace instructions

The user is Arnav Gupta, the "partner" in the supplied planning PDFs. He owns firmware, AXI integration and HDMI graphics. Krishna owns microphone/PWM/audio DSP and the FIR accelerator. This is a NEW Vivado/Vitis 2022.2 project; Lab 7 under `reference` is reference/reuse material.

Read `docs/VoiceLab_Baseline_AI_Handoff.md` as the ongoing project specification, `docs/INTERFACE_CONTRACT.md` for implemented interfaces, and `docs/STATUS.md` for measured progress. Explicit user instructions supersede document suggestions. Keep planned work distinct from tested work. Krishna's sources were not supplied during initial implementation; compare actual ports/behavior when they arrive rather than replacing his subsystem.

Keep RTL modular and match the provided Lab 7 SystemVerilog style (`logic`, `always_ff`, `always_comb`, named ports). Change RTL, C register definitions and interface documentation together. Audio/control share the BD-generated 100 MHz clock. Graphics uses coherent snapshot handshakes, not raw asynchronous sample/configuration buses.

Prioritize the physical bypass/FIR baseline. Defer particles, robot/echo, DDR3, SD and advanced DSP. The debug top and its bitstream are synthetic graphics/UART bring-up only, not a live-audio demonstration. Never claim hardware/timing validation from simulation alone.

Run the focused tests affected by a change. Inspect timing, utilization, inferred waveform BRAM and CDC on an integrated build. Keep the matching bitstream, XSA and ELF together. Preserve source attribution and record AI assistance. Do not guess board pins, BSP symbols or Krishna's module names.
