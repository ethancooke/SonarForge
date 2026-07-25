# AGENTS.md — SonarForge

This file exists so that any contributor or AI coding assistant can pick up the project with minimal reliance on chat history.

**Goal**: Make the entire project state, architecture, plan, constraints, and current status fully legible from the files in this repository.

---

## Project Summary

SonarForge is a free, open-source, native macOS system-wide parametric equalizer for Apple Silicon, targeting macOS 14.2 and later.

It is deliberately narrow in scope: high-quality parametric EQ + real-time spectrum analysis + excellent AutoEQ headphone profile support, with a clean SwiftUI experience and menu bar integration. No AU hosting, no spatial audio, no convolution, no monetization.

**Post-MVP status**: The MVP is delivered (see `STATE.md`). Optional post-MVP work may include **app selection for process taps** (exclude/include processes via `CATapDescription`) — see `DECISIONS.md` D-017. Default behavior remains system-wide.

**Non-negotiables**:
- Real-time audio must be stable, low-CPU, and artifact-free.
- The audio engine must remain cleanly separated from the UI.
- All processing is strictly local.

---

## Read These Files First (in order)

When starting work, a new agent **must** read the following in this sequence:

1. `AGENTS.md` (this file) — Handoff instructions and current context.
2. `README.md` — High-level vision, scope, and philosophy.
3. `VISION.md` — The original detailed project requirements (preserved).
4. `ARCHITECTURE.md` — The authoritative technical design. Especially:
   - Guiding Principles
   - Audio path (capture via CATap, processing, output, bypass)
   - Threading and concurrency model
   - DSP approach (biquad + vDSP)
5. `DECISIONS.md` — Architectural Decision Records (why major choices were made: platform, capture, render topology, lock-free parameter path, audio-input entitlement, optional app-selection taps D-017, etc.).
6. `Documentation/AUDIO_PATH.md` — **The authoritative reference for the live audio path** as actually built: tap → private aggregate → HAL IOProc, gain staging, EQ integration, spectrum analysis, threading model, measured characteristics, and dev gotchas. Read this before touching audio code.
7. `STATE.md` — Current project state (phase status table, what exists, immediate next steps).
8. `Documentation/Xcode-Setup.md` — Exact Xcode project settings (deployment target 14.2, arm64 only; project is generated from `project.yml` via XcodeGen).
9. `Documentation/GETTING_STARTED.md` — How to build and run locally.
10. `CONTRIBUTING.md` — Process expectations and pre-PR quality gates (tests + lint).

Supporting docs as needed: `DEVELOPMENT_PLAN.md` (the original phased roadmap — now a historical record; the MVP is delivered, so treat it as context, not marching orders), `Documentation/SIGNING.md` (release credentials), `PRIVACY.md` / `NOTICE` / `SECURITY.md`.

After the reading list above, skim the source under `Sources/SonarForge/` (the `Audio/` and `DSP/` layers especially) to understand the implementation. `STATE.md` § "Where Things Live" maps the modules.

---

## Key Locked Decisions (Do Not Revisit Without Explicit Discussion)

- **Minimum macOS**: 14.2 (chosen because this is where Core Audio Taps / `CATapDescription` + `AudioHardwareCreateProcessTap` are documented as stable by Apple).
- **Architecture support**: Apple Silicon (arm64) **only**. No Intel / x86_64. This is a hard requirement.
- **Capture mechanism**: Core Audio Process Taps (driverless) is the primary and preferred approach. A user-space audio driver is explicitly deferred. (Validated: the CATap path captures cleanly, including Netflix browser DRM — see AUDIO_PATH.md.)
- **Scope discipline**: Prefer focused, high-quality audio work over feature breadth. Hard non-goals remain AU hosting, spatial audio, convolution/FIR, and monetization. **App selection (process taps)** is an approved *optional* post-MVP direction (D-017), not a hard ban — implement only when prioritized; do not expand into a full per-app mixer without discussion.
- **Audio thread sanctity**: No allocations, locks, or heavy work on the real-time render thread. Parameter updates must use lock-free / double-buffered / atomic mechanisms.

These decisions were confirmed by the project owner in conversation and are now reflected across the documentation.

---

## Current Project State

`STATE.md` is the single source of truth for project status (version, phase table, what exists, immediate next steps). Read it before starting work. Locked architectural choices live in `DECISIONS.md`.

---

## Important Technical Context

- Primary audio capture: `CATapDescription` + `AudioHardwareCreateProcessTap` (today: global tap, exclude own PID, `muteBehavior = .muted`). Optional future: process exclude/include lists (D-017).
- Processing runs in a single HAL IOProc on a private aggregate device — **not** `AVAudioEngine` (see `DECISIONS.md` D-007 and `Documentation/AUDIO_PATH.md`).
- DSP uses Direct Form II Transposed biquads (RBJ cookbook coefficients).
- Spectrum analysis uses Accelerate `vDSP`.
- Profiles are plain Codable JSON for easy import/export and AutoEQ compatibility.
- Attribution for AutoEQ / oratory1990 profiles must be prominent and non-removable.

See `ARCHITECTURE.md` for the full data flow diagram and threading rules.

---

## How to Continue Work

1. Check `STATE.md` for current status and the prioritized next steps.
2. When implementing audio-related changes, update `Documentation/AUDIO_PATH.md` with:
   - Threading model
   - Measured CPU impact (Instruments / the `--debug-log-spectrum-file` probe)
   - Bypass behavior
   - Device / sample rate change handling
3. Run the pre-PR quality gates in `CONTRIBUTING.md` (tests + SwiftLint) before declaring anything done; CI enforces them on every push.
4. Record any new architectural decision in `DECISIONS.md` (next free ID is **D-018**; D-015 was skipped).

---

## Common Pitfalls for Agents

- Assuming a virtual audio driver is still the way to go (it is not — CATap is the chosen path).
- Starting the pretty frequency response curve editor before a stable passthrough + bypass exists.
- Ignoring the "Apple Silicon only + macOS 14.2" constraints when suggesting build settings or CI changes.
- Treating every non-MVP idea as free to implement (still prefer demand + decision records; hard non-goals still apply).
- Doing work on the audio thread that violates real-time constraints.

---

## Files That Should Stay in Sync

When making changes, keep these consistent:
- `README.md` (public-facing target platform and scope)
- `VISION.md` (original requirements)
- `ARCHITECTURE.md` (technical truth)
- `DECISIONS.md` (why decisions were made)
- `DEVELOPMENT_PLAN.md` (sequencing and chunk definitions)
- `STATE.md` (living current status)
- `AGENTS.md` (this file — update the reading list and status pointers when the handoff story changes)

---

This file + the documents it points to are intended to allow a new agent (in a fresh context or different tool) to continue development effectively without needing the full previous chat transcript.

If something important is missing from these files that a new agent would need, add it here or to the referenced documents.
