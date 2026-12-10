# AGENTS.md — SonarForge

## Scope & Product Judgment
- Focused native macOS system-wide parametric EQ + spectrum analyzer + AutoEQ profile manager.
- Hard non-goals: AU/plugin hosting, spatial/3D audio, convolution/FIR, monetization, or full per-app volume mixing/multi-profile routing.
- Approved optional direction (when prioritized): process-tap app selection (exclude/include lists via `CATapDescription`) feeding the existing single EQ chain; system-wide remains the default.
- Preserve prominent, non-removable source attribution on AutoEQ-imported profiles.

## Audio & DSP Judgment Calls
- Critical-listening philosophy: never add always-on nonlinear coloration. Any safety limiter or effect must be opt-in (default off) and bit-exact pass-through when bypassed or settled off.
- Ramp gain/effect transitions on the render thread to avoid clicks; reset DSP filter/envelope state on bypass→active transitions and re-apply profile DSP state on every engine restart or sample-rate change.
- Call AEC limitation: because the tap mutes direct app output and re-renders with ~10 ms latency, Bypass does not restore speaker echo cancellation on voice/video calls (only stopping the engine or using headphones does).

## SwiftUI Performance Traps
- Keep 20 Hz spectrum/visualizer rendering off the main SwiftUI body path: poll `SpectrumFeed`/`WaveformFeed` via `CVDisplayLink` rather than binding live arrays into `ContentView` or SwiftUI `Canvas` (slider/button tracking stalls main-run-loop Canvas redraws).
- Keep continuous slider drags (gain, preamp, crossfeed) isolated in leaf views with local `@State`; push live scalar updates to the engine during drag and persist `EQProfile` JSON to disk only on gesture end.
- Do not pause visualizers on `willResignActive`; keep animating while on-screen, and pause only when hidden, miniaturized, or fully occluded.

## Build, Verification & Dev Quirks
- `project.yml` is the source of truth for targets/build settings/entitlements. After adding/removing Swift files or changing settings, run `xcodegen generate` and commit both `project.yml` and `SonarForge.xcodeproj`.
- Quality gates (enforced by CI, including `ArchitectureInvariantTests` and custom SwiftLint rules):
  - `swiftlint lint Sources`
  - `xcodebuild -project SonarForge.xcodeproj -scheme SonarForge -destination 'platform=macOS,arch=arm64' test`
- Stale ad-hoc TCC hang after local Debug rebuilds (`AudioDeviceCreateIOProcIDWithBlock` wedged in `.starting`): run `tccutil reset All com.sonarforge.SonarForge`, relaunch, and re-grant System Audio Recording.
