## Summary

What does this PR change and why?

## Related Issue

Fixes #

## Audio Path Notes (if touching Audio/ or DSP/)

- Bypass behavior verified (bit-exact passthrough when bypassed).
- Device / sample-rate change handling considered.
- Manual listening / CPU notes:

## Verification

- [ ] `swiftlint lint Sources` passes (0 errors).
- [ ] `xcodebuild -project SonarForge.xcodeproj -scheme SonarForge -destination 'platform=macOS,arch=arm64' test` passes.
- [ ] If files or build settings changed, `xcodegen generate` was run and committed.
