# VoiceLab audio-reactive particle engine

The visualizer is in the upper-left HDMI panel. Press **E** to enable audio,
then speak or replay a clip. The octagon expands with the output envelope,
pulses on sharp rises, and deforms as signed PCM moves its eight facets.
Violet bass particles are larger and travel farther. Cyan midrange particles
are medium-sized, and pink treble particles are smaller and can twinkle.
Mute lets the shape settle and existing particles fade.

The visualizer is built on the latest fetched `origin/main` checkout
(`5afc9f1`). The upper-left panel keeps the separate input and output
peak readings with compact bars. Clip controls and the two waveform
plots remain available. No additional firmware controls are required.

## Hardware path

- [particle_audio_features.sv](../rtl/particle_audio_features.sv) passively
  observes processed PCM, after the selected audio effect and volume. It
  measures a broadband envelope and three broad frequency bands with
  one-pole filters and 256-sample magnitude windows. It publishes eight
  signed PCM samples for the contour and a decaying onset-strength
  value derived from increases over a slower level estimate.
- [graphics_top.sv](../rtl/graphics_top.sv) sends the complete feature
  vector over a bundled-data request/acknowledge mailbox. New video
  state is latched at vertical blank. This tap does not backpressure
  audio. Filter settings account for the 16 and 40 kHz builds.
- [particle_engine.sv](../rtl/particle_engine.sv) updates 32 slots in 32
  pixel clocks during blanking. It eases the level and contour between
  frames. Up to four particles spawn per frame, with quarter-pixel
  positions, outward velocity, a lifetime, and a frequency-dependent
  palette. Beat accents boost speed and brightness. The raster adds a
  dim halo around each particle and fades sprites as they age.
- [particle_shape.sv](../rtl/particle_shape.sv) intersects eight half
  planes to maintain continuous polygon edges while the facets move.
  Inner fill, a bright rim and two outer halo levels create the glow.
  The composite uses the existing registered draw coordinates without
  adding pixel latency or requiring a framebuffer.

## Verification and deployment

Run `./scripts/run_tests.ps1 -TestNames tb_reactive_particles,tb_graphics,tb_ui_renderer,tb_voicelab_system`.
The particle bench checks band classification at both sample rates,
onset and decay, geometry expansion and deformation, particle motion,
the bass/treble size difference, and clipping. The graphics bench drives
the raster from PCM through the audio-to-pixel mailbox and checks that the
waveforms and dashboard continue to render.

All 30 configured Vivado testbenches passed. The DDR-configured graphics
subsystem routed out of context with +2.738 ns audio setup slack and
+22.029 ns pixel setup slack, with +0.100 ns hold slack in both clocks.
Both waveform block RAMs were retained. The graphics used no DSP blocks.
The CDC report lists clock-enable-controlled bundled-data paths (CDC-15).
The mailbox holds its feature vector until the destination acknowledges
it through the synchronized handshake. Full-board timing and HDMI
observation remain pending.

Rebuild the `ddr` or `live` target in Vivado/Vitis 2022.2 for board use.
Use the matching hardware and firmware artifacts for the chosen build.
Codex assisted with implementation and verification.
