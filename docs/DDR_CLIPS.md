# DDR3 clips at 40 kHz

The `ddr` target uses the Urbana's DDR3 for three 120-second clip slots.
Each stores up to 9,600,000 bytes of mono signed 16-bit PCM. Clip metadata
is volatile and reset clears the library. The `live` target keeps the
16 kHz BRAM implementation.

The existing 2 MHz microphone clock and 80 kHz CIC/FIR intermediate path
are retained. Taking every second low-pass result yields 40 kHz. The
6.5 kHz capture filter and board analog audio output still limit audible
bandwidth. The programmable FIR's frequency response scales with the
sample rate. Its 16-tap moving-average preset has its first null at
2.5 kHz on DDR, versus 1 kHz on the BRAM target.

The FPGA packs four samples per 64-bit transfer and replays them at the
audio sample cadence. SmartConnect crosses to the memory controller's
clock. The controller uses [Real Digital's Urbana DDR3 configuration](https://www.realdigital.org/doc/496fed57c6b275735fe24c85de5718c2).

Run from the repository root with Vivado and Vitis 2022.2.

```powershell
.\scripts\build_all_live.ps1 -Target ddr
& 'D:/Vitis/2022.2/bin/xsct.bat' scripts/program_live.tcl tcp:127.0.0.1:3121 ddr
```

Workspaces are `vivado_ddr` and `vitis_workspace_ddr`. The DDR build
emits the matching BIT, XSA and ELF under `build/ddr`.

1. Send **S** over UART at 115200 8N1. Look for `DDR ready=1 error=0 rate=40000`.
2. Press **E**, select a slot with **3**, **4** or **5**, and use **R** to
   record and stop. Try a clip longer than four seconds. The slot becomes
   occupied after its final DDR response, and HDMI shows whole seconds.
3. Press **P** and check the full playback. Test Normal/FIR, Clean and **X**
   delete. Check **S** for DDR errors or missed audio deadlines.

In the DDR variant, the clip status register (`0x28`) sets bit 31.
Register `0x2c` reports calibrated in bit 9, a storage error in bit 8,
and the active duration in seconds in bits 7:0. Per-slot durations at
`0x38` use seconds. The legacy sample-count field saturates at 65,535.
A failed DDR write prevents the clip from becoming occupied, and a
playback underrun returns to the live microphone.
