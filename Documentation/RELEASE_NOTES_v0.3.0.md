# SonarForge v0.3.0

> Canvas-first UI redesign, native Retina visualizers, "running but no audio" detection, clearer Bypass feedback, and major CPU/responsiveness wins — still a focused system-wide parametric EQ for Apple Silicon.

## Requirements

- macOS 14.2 or later, Apple Silicon (M1 or newer). No Intel support.
- "System Audio Recording" permission (requested on first engine start).

## New & Improved

### UI & Visualizers
- **Canvas-first window layout** — engine status, output device picker, Start/Stop (`⇧⌘E`), and Reset now live in a unified macOS toolbar pill with an on-demand banner for idle, starting, error, and no-input states (collapsing to zero height when running normally). Profile, Bypass, A/B compare, and visualization controls share a single responsive header bar above the graph; **Gain Staging** and **Crossfeed** sit side-by-side in a balanced 2-column footer; and the redundant right-edge Bands reveal strip has been removed.
- **Native Retina visualizer rendering** — all CPU visualizers (Frequency Response spectrum overlay, Vectorscope, Correlation, Bars, Oscilloscope, VU/PPM, Matrix Rain, Particles) now render at full 1:1 native Retina resolution with crisp CoreText typography, zero-copy CoreGraphics backing, and readable translucent pills behind the EQ graph's dB axis labels.
- **Input liveness detection** — detects when the engine is running without receiving any audio (for example, a denied or stale System Audio Recording permission delivering digital zeros) or if the render loop stalls, surfacing clear status in the toolbar and menu bar plus inline recovery links to Privacy Settings, Reset Audio Engine, and Troubleshooting — while keeping normal paused playback quiet (`Running · quiet`).
- **Clearer Bypass state** — turning Bypass on dims the configured EQ curve to a dashed outline, fades band footprints, draws a solid orange `0 dB` reference line representing true pass-through, and shows a `Bypassed — EQ not applied` badge (with a speaker-call echo-cancellation note in the Bypass tooltip).
- **Responsive Bands sidebar** — compact header labels and tightened band columns prevent clipping on narrow windows when the Bands sidebar is open.

### Performance & Reliability
- **Lower CPU & instant visualizer resume** — removed unused 20 Hz MainActor spectrum hops, gated output-level meter polling to when the meter is visible, cancelled the 20 Hz FFT analysis timer while visualizers are hidden or menu-bar-only, and kept live audio buffered so reopening visualizers resumes immediately without refilling a full FFT window.
- **Faster DSP & graph interaction** — vectorized output sample-peak scanning with `vDSP_maxmgv`, precomputed unit-circle trig tables for smooth EQ curve dragging, halved profile launch disk I/O, and skipped redundant curve redraws and unchanged profile saves.
- **Safety, memory, & quality gates** — fixed `CFString` ownership in device enumeration, added NaN-safe guards across DSP/analysis paths, pruned dead code, and added automated CI architecture, RT-safety, and SwiftLint invariants (133 unit tests).

## Known Limitations

- Apps using exclusive audio access or certain DRM paths may bypass the system
  tap (Netflix in a browser is confirmed working; some protected players may not).
- A brief gap is expected while switching output devices (the capture path is
  rebuilt with a fade).
- AirPlay output behavior is untested. USB DACs and Bluetooth have been
  owner-validated on M4 Pro hardware.
- No optional output limiter yet — use the clip indicator and negative preamp
  for headroom (especially with boosted AutoEQ profiles).

## Disclaimer

Provided "AS IS" without warranty (Apache 2.0 §7–8). EQ boosts can make audio
much louder — start at low volume with new profiles and protect your hearing
and equipment. SonarForge collects no data (see PRIVACY.md).

## Install

Open `SonarForge-0.3.0.dmg` and drag SonarForge to Applications. Signed and
notarized — opens with a single confirmation, no Gatekeeper workaround. A
`.zip` is also attached as an alternative.

## Checksums

- `SonarForge-0.3.0.dmg` — `shasum -a 256`: `6df5f57ca699e0c288a47a867891a06801e49161679946a576840486cbad69a6`
- `SonarForge-0.3.0.zip` — `shasum -a 256`: `08244fffdde1e6bea289459704a07315480b8d5fedf3f0226daf3495246547a3`

## Attribution

Headphone corrections via the [AutoEQ project](https://autoeq.app) and the
measurement community (oratory1990 et al.). Licensed under the
Apache License 2.0.
