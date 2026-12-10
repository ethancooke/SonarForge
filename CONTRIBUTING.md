# Contributing to SonarForge

SonarForge is a focused, open-source macOS parametric equalizer targeting macOS 14.2+ on Apple Silicon (`arm64` only).

## Setup & Build

1. Ensure Xcode 16+ on Apple Silicon and Homebrew `xcodegen` + `swiftlint`.
2. Open `SonarForge.xcodeproj` and run the `SonarForge` scheme (grant **System Audio Recording** when prompted).
3. Never hand-edit build settings or entitlements in Xcode — edit `project.yml` and run `xcodegen generate`.

## Quality Gates (CI-Enforced)

Run both before opening a PR:

- **Lint**: `swiftlint lint Sources` (includes custom architectural and realtime-safety rules; errors fail CI).
- **Tests**: `xcodebuild -project SonarForge.xcodeproj -scheme SonarForge -destination 'platform=macOS,arch=arm64' test` (includes `ArchitectureInvariantTests` enforcing platform, entitlement, module-boundary, and lock-free contracts).

## PR & Release Notes

- Keep PRs scoped; check `README.md` Non-Goals before proposing large features.
- Include unit tests for DSP, profile, or parser changes, and manual listening notes for audio-path changes.
- Releases follow SemVer. Push tag `vX.Y.Z` to trigger `.github/workflows/release.yml`; fill notes from `Documentation/RELEASE_NOTES_TEMPLATE.md`. See `Documentation/SIGNING.md` for release credentials.
