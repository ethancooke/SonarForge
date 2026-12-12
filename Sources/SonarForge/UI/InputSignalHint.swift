import SwiftUI

/// Inline guidance shown under the engine controls when the engine is
/// `.running` but not actually receiving or rendering audio. Silent (no view)
/// in the normal states, so it never competes with the controls.
struct InputSignalHint: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        switch appModel.inputSignalStatus {
        case .neverReceived:
            VStack(alignment: .leading, spacing: 6) {
                Text("No audio has come in since the engine started. If nothing is playing, "
                    + "play something. If audio *is* playing, macOS is probably blocking System "
                    + "Audio Recording — a denied permission delivers silence, not an error.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Open Privacy Settings") { appModel.openPrivacySettings() }
                    Button("Troubleshooting…") { appModel.showingTroubleshooting = true }
                }
                .controlSize(.small)
            }
        case .stalled:
            VStack(alignment: .leading, spacing: 6) {
                Text("The engine stopped processing audio — system sound is muted until it "
                    + "recovers. Reset the audio engine to rebuild the capture path.")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Reset Audio Engine") { appModel.resetAudioEngine() }
                    Button("Troubleshooting…") { appModel.showingTroubleshooting = true }
                }
                .controlSize(.small)
            }
        case .unknown, .receiving, .quiet:
            EmptyView()
        }
    }
}

extension InputSignalStatus {
    /// Whether the running state should be shown as a warning (yellow), not
    /// healthy (green). `.quiet` stays green: paused playback is normal.
    var isRunningWarning: Bool {
        self == .neverReceived || self == .stalled
    }
}
