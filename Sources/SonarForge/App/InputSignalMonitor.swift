import Foundation

/// What the running engine is actually receiving, as opposed to merely being
/// in the `.running` state. Lets the UI avoid a green "Running" light that is
/// silently lying (see `InputSignalMonitor`).
enum InputSignalStatus: Equatable, Sendable {
    /// Not running, or too early after start to judge.
    case unknown
    /// Non-zero audio arrived recently.
    case receiving
    /// Audio arrived earlier this run but has been digitally silent since —
    /// almost always "nothing is playing" (paused music).
    case quiet
    /// Running for a while with *no* non-zero sample since start. A denied or
    /// stale System Audio Recording permission delivers exact zeros rather
    /// than an error, so this is its only observable signature (it is also
    /// what "nothing has played yet" looks like — UI copy must say both).
    case neverReceived
    /// The HAL stopped calling the IO block: nothing is being rendered, and
    /// because the tap mutes direct app output, the user hears silence.
    case stalled
}

/// Pure state machine over successive `AudioInputActivity` snapshots.
/// Main-actor owner polls it at a low rate; all timing is injected so it is
/// deterministic under test.
struct InputSignalMonitor {
    /// No signal at all for this long after start → `.neverReceived`.
    static let neverReceivedAfter: TimeInterval = 6
    /// Signal seen this run, then none for this long → `.quiet`.
    static let quietAfter: TimeInterval = 1.5
    /// Render counter frozen for this long → `.stalled`.
    static let stalledAfter: TimeInterval = 3

    private var runStart: Date
    private var lastActivity: AudioInputActivity?
    private var lastCycleAdvance: Date
    private var lastSignal: Date?

    init(now: Date) {
        runStart = now
        lastCycleAdvance = now
    }

    /// Call when the engine (re)enters `.running`; forgets the previous run.
    mutating func reset(now: Date) {
        self = InputSignalMonitor(now: now)
    }

    mutating func observe(_ activity: AudioInputActivity, now: Date) -> InputSignalStatus {
        guard let previous = lastActivity else {
            // First snapshot is only a baseline: counters are cumulative across
            // engine runs, so their absolute values say nothing about this run.
            lastActivity = activity
            lastCycleAdvance = now
            return .unknown
        }
        if activity.renderCycles != previous.renderCycles { lastCycleAdvance = now }
        if activity.signalCycles != previous.signalCycles { lastSignal = now }
        lastActivity = activity

        if now.timeIntervalSince(lastCycleAdvance) >= Self.stalledAfter {
            return .stalled
        }
        if let lastSignal {
            return now.timeIntervalSince(lastSignal) < Self.quietAfter ? .receiving : .quiet
        }
        return now.timeIntervalSince(runStart) >= Self.neverReceivedAfter ? .neverReceived : .unknown
    }
}
