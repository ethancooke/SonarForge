import Foundation
import CoreAudio

/// Lifecycle state of the audio engine, surfaced to the UI layer.
public enum AudioEngineState: Equatable, Sendable {
    case idle
    case starting
    case running
    case failed(String)

    public var description: String {
        switch self {
        case .idle:               "Idle"
        case .starting:           "Starting…"
        case .running:            "Running"
        case .failed(let reason): "Failed: \(reason)"
        }
    }
}

/// Render-thread liveness counters (monotonic, wrapping). Consumers compare
/// successive snapshots: only *changes* are meaningful, never absolute values.
public struct AudioInputActivity: Equatable, Sendable {
    /// Advances on every realtime IO cycle — stops if the HAL stops calling us.
    public var renderCycles: UInt64
    /// Advances on every IO cycle whose captured input held any non-zero sample.
    /// A denied System Audio Recording tap delivers exact digital zeros, so this
    /// never advancing while `renderCycles` does is the "running but deaf" signature.
    public var signalCycles: UInt64

    public init(renderCycles: UInt64, signalCycles: UInt64) {
        self.renderCycles = renderCycles
        self.signalCycles = signalCycles
    }
}

/// Narrow boundary between the UI layer and the real-time audio engine (see DECISIONS.md D-004).
/// The engine has no SwiftUI/AppKit dependencies; the UI talks to it only through this protocol.
///
/// Threading contract:
/// - All methods are safe to call from the main thread; they hand work off internally.
/// - `onStateChange` is invoked on an arbitrary background queue; the observer is
///   responsible for hopping to the main actor before touching UI state.
public protocol AudioEngineProtocol: AnyObject {
    var state: AudioEngineState { get }
    var onStateChange: ((AudioEngineState) -> Void)? { get set }

    /// Spectrum snapshots (preEQ dB bins, postEQ dB bins), ~20 Hz while enabled
    /// and running. Called on a background queue.
    var onSpectrum: (([Float], [Float]) -> Void)? { get set }
    /// Post-EQ PCM snapshot (mono + stereo + levels + correlation), ~20 Hz.
    /// Called on a background queue.
    var onWaveform: ((WaveformSnapshot) -> Void)? { get set }
    /// Enables/disables spectrum + waveform capture + analysis entirely (CPU saver).
    func setSpectrumEnabled(_ enabled: Bool)

    func start()
    func stop()

    func setBypass(_ bypassed: Bool)
    func setPreamp(_ db: Double)
    func setOutputGain(_ db: Double)

    /// Enables/disables headphone crossfeed live (independent of a full profile
    /// reload). Ramped on the render thread, so it is click-free.
    func setCrossfeedEnabled(_ enabled: Bool)
    /// Sets crossfeed strength (0…1). Ramped on the render thread.
    func setCrossfeedAmount(_ amount: Double)

    func loadProfile(_ profile: EQProfile)

    /// Selects the output device by UID. Pass nil to follow the system default output.
    /// Takes effect immediately if the engine is running (brief reconfiguration).
    func selectOutputDevice(uid: String?)

    // MARK: - Output level / digital clip (post-gain sample peak)

    /// Absolute sample peak of the most recent output buffer (linear, 1.0 = 0 dBFS).
    /// Measured after EQ, crossfeed, and gain — what we hand to Core Audio.
    func latestOutputPeakLinear() -> Float
    /// Sticky flag: any sample with |x| ≥ 1.0 since the last `clearOutputClipLatch()`.
    func outputClipLatched() -> Bool
    /// Clears the sticky digital-clip latch (UI calls after acknowledging / holding).
    func clearOutputClipLatch()

    // MARK: - Input liveness

    /// Current render/input liveness counters (cheap relaxed atomic loads).
    func inputActivity() -> AudioInputActivity
}
