# SonarForge v0.2.2

> Bug-fix and toolchain parity release — fixes graph editor mouse selection and double-click band creation (#4), overlapping handle dragging, and moves CI release builds onto macOS 26.

## Requirements

- macOS 14.2 or later, Apple Silicon (M1 or newer). No Intel support.
- "System Audio Recording" permission (requested on first engine start).

## Fixed / improved

- **Graph editor mouse editing & double-click (#4)** — moved handle `.contentShape(Circle())`, `.onHover`, `DragGesture`, `.contextMenu`, `.help`, and accessibility modifiers *before* `.position()` and bound `DragGesture` to a named graph coordinate space. Previously, `.onHover` after `.position()` expanded the drag hit area across the entire graph on macOS 14/15 SDK builds, causing clicks, drags, and double-clicks anywhere on the graph to grab and move the last band instead of editing the clicked band or adding a new one.
- **Overlapping band handles** — the currently selected band now renders at a higher z-index, so selecting an earlier band when two bands share coordinates (such as clicking **+ Add Band** twice) drags the selected band rather than always grabbing the last band.
- **Dev / release SDK parity** — release builds now run on Apple Silicon `macos-26` runners (matching local Xcode 26 builds while keeping the macOS 14.2 deployment target).
- **Dependencies & build hygiene** — updated `swift-atomics` to `1.3.1`, updated CI actions (`actions/checkout` `v7.0.1`, `softprops/action-gh-release` `v3.0.5`), added graph editor regression tests (`FrequencyResponseEditorTests`), and resolved all Release compiler warnings.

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

- `SonarForge-0.2.2.dmg` — `shasum -a 256`: _filled from CI release artifacts_
- `SonarForge-0.2.2.zip` — `shasum -a 256`: _filled from CI release artifacts_

## Attribution

Headphone corrections via the [AutoEQ project](https://autoeq.app) and the
measurement community (oratory1990 et al.). Licensed under the
Apache License 2.0.
