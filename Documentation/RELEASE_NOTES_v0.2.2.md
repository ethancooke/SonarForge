# SonarForge v0.2.2

> Focused bug-fix follow-up to v0.2.1 — fixes graph editor mouse editing and double-click band creation (#4), overlapping band selection, and moves release builds to macOS 26.

## Requirements

- macOS 14.2 or later, Apple Silicon (M1 or newer). No Intel support.
- "System Audio Recording" permission (requested on first engine start).

## Fixed / improved

- **Graph editor mouse editing & double-click (#4)** — clicking or dragging a band handle now edits that band instead of switching to and moving the last band, and double-clicking empty space adds a new band at the cursor as intended.
- **Overlapping band handles** — selecting a band in the sidebar now brings its handle to the front, so dragging overlapping bands (such as after clicking **+ Add Band** twice) moves the selected band rather than always grabbing the last one.
- **macOS 26 SDK release builds** — release binaries are now built on Apple Silicon `macos-26` runners (matching local Xcode 26 builds while keeping the macOS 14.2 deployment target).
- **Dependencies & build hygiene** — updated `swift-atomics` to `1.3.1`, added graph editor regression tests, resolved Release compiler warnings, and added defensive CI timeouts.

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

Open `SonarForge-0.2.2.dmg` and drag SonarForge to Applications. Signed and
notarized — opens with a single confirmation, no Gatekeeper workaround. A
`.zip` is also attached as an alternative.

## Checksums

- `SonarForge-0.2.2.dmg` — `shasum -a 256`: `c0802dee7f41b2f89cfcbb0319c3c28b9ec689b9280b1f476f58a1de84a87cea`
- `SonarForge-0.2.2.zip` — `shasum -a 256`: `b4372579b1949898264ce4ce25cb7d7e81aeb77ae15113b96924f59031167133`

## Attribution

Headphone corrections via the [AutoEQ project](https://autoeq.app) and the
measurement community (oratory1990 et al.). Licensed under the
Apache License 2.0.
