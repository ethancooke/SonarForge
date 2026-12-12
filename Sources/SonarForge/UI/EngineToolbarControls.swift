import SwiftUI

/// Compact engine lifecycle cluster for the window toolbar:
/// status dot + short status label, output device picker, Start/Stop, Reset.
/// Isolated as its own view so engine-state and input-liveness updates never
/// re-render the EQ editor, sliders, or band list.
struct EngineToolbarControls: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Circle()
                    .fill(stateColor)
                    .frame(width: 8, height: 8)
                Text(statusLabel)
                    .font(.callout)
                    .lineLimit(1)
                    .fixedSize()
            }
            .help(statusTooltip)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Audio engine status: \(statusLabel)")

            Divider()
                .frame(height: 14)

            Menu {
                Button {
                    appModel.selectedOutputUID = nil
                } label: {
                    if appModel.selectedOutputUID == nil {
                        Label("System Default", systemImage: "checkmark")
                    } else {
                        Text("System Default")
                    }
                }
                ForEach(appModel.outputDevices) { device in
                    Button {
                        appModel.selectedOutputUID = device.uid
                    } label: {
                        if appModel.selectedOutputUID == device.uid {
                            Label(device.name, systemImage: "checkmark")
                        } else {
                            Text(device.name)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "speaker.wave.2")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text(selectedOutputName)
                        .font(.callout)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: 165, alignment: .leading)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Output device: \(selectedOutputName)")
            .help("Output device SonarForge renders to")

            Divider()
                .frame(height: 14)

            HStack(spacing: 8) {
                Button {
                    appModel.toggleEngine()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: startStopSymbol)
                            .font(.system(size: 10, weight: .semibold))
                        Text(startStopTitle)
                            .font(.callout.weight(.medium))
                    }
                }
                .buttonStyle(.borderless)
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .fixedSize()
                .disabled(isStarting)
                .help(appModel.isProcessing
                      ? "Stop the audio engine (⇧⌘E)"
                      : "Start the audio engine (⇧⌘E)")

                Button {
                    appModel.resetAudioEngine()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.borderless)
                .disabled(!appModel.isProcessing)
                .accessibilityLabel("Reset audio engine")
                .help(appModel.isProcessing
                      ? "Reset the audio engine — full teardown and rebuild of the capture path."
                      : "Start the engine first to reset the audio capture path.")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
    }

    private var selectedOutputName: String {
        guard let uid = appModel.selectedOutputUID,
              let match = appModel.outputDevices.first(where: { $0.uid == uid }) else {
            return "System Default"
        }
        return match.name
    }

    private var isStarting: Bool {
        if case .starting = appModel.engineState { return true }
        return false
    }

    private var startStopTitle: String {
        if appModel.isProcessing { return "Stop" }
        if isStarting { return "Starting…" }
        return "Start"
    }

    private var startStopSymbol: String {
        appModel.isProcessing ? "stop.fill" : "play.fill"
    }

    /// Short status copy suited for a toolbar pill; full error details live in
    /// `EngineStatusBanner` below the toolbar.
    private var statusLabel: String {
        switch appModel.engineState {
        case .idle:     "Idle"
        case .starting: "Starting…"
        case .failed:   "Failed"
        case .running:
            switch appModel.inputSignalStatus {
            case .unknown, .receiving: "Running"
            case .quiet:               "Running · quiet"
            case .neverReceived:       "No audio"
            case .stalled:             "Not processing"
            }
        }
    }

    private var statusTooltip: String {
        switch appModel.engineState {
        case .idle:
            "Audio engine is stopped."
        case .starting:
            "Audio engine is starting…"
        case .failed(let reason):
            reason
        case .running:
            switch appModel.inputSignalStatus {
            case .unknown, .receiving:
                "Audio engine is running and processing system audio."
            case .quiet:
                "Audio engine is running; no audio is currently playing."
            case .neverReceived:
                "Engine started, but no audio has arrived yet (nothing playing, or System Audio Recording permission is denied)."
            case .stalled:
                "Engine stopped processing audio. Reset the audio engine to recover."
            }
        }
    }

    private var stateColor: Color {
        switch appModel.engineState {
        case .idle:     .gray
        case .starting: .yellow
        case .running:  appModel.inputSignalStatus.isRunningWarning ? .yellow : .green
        case .failed:   .red
        }
    }
}

/// On-demand guidance strip below the toolbar. Collapses completely to nothing
/// when the engine is running normally so the EQ graph gets maximum height.
struct EngineStatusBanner: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        switch appModel.engineState {
        case .starting:
            banner(tint: .yellow) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Starting… If this hangs, macOS is often waiting on or blocking "
                        + "System Audio Recording permission (especially after a rebuild). "
                        + "A timeout is reported after about 10 seconds.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Open Privacy Settings") {
                        appModel.openPrivacySettings()
                    }
                    .controlSize(.small)
                }
            }
        case .failed(let reason):
            banner(tint: .red) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                    if looksLikePermissionFailure(reason) {
                        Text("Tip: after a Debug rebuild the system sometimes keeps a stale "
                            + "permission entry. Open Privacy Settings, toggle SonarForge off/on, "
                            + "or run: tccutil reset All com.sonarforge.SonarForge — then relaunch.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 8) {
                        Button("Open Privacy Settings") {
                            appModel.openPrivacySettings()
                        }
                        Button("Retry") {
                            appModel.startEngine()
                        }
                        Button("Troubleshooting…") {
                            appModel.showingTroubleshooting = true
                        }
                    }
                    .controlSize(.small)
                }
            }
        case .running:
            if appModel.inputSignalStatus.isRunningWarning {
                banner(tint: .orange) {
                    InputSignalHint()
                }
            }
        case .idle:
            banner(tint: .secondary) {
                HStack(spacing: 10) {
                    Image(systemName: "waveform.badge.mic")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("Engine stopped — play audio in another app and start the engine to process system sound.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Button("Start Engine") {
                        appModel.startEngine()
                    }
                    .controlSize(.small)
                    .fixedSize()
                }
            }
        }
    }

    private func banner<Content: View>(tint: Color, @ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(tint.opacity(0.22), lineWidth: 1)
            )
    }

    private func looksLikePermissionFailure(_ reason: String) -> Bool {
        let lower = reason.lowercased()
        return lower.contains("permission")
            || lower.contains("timed out")
            || lower.contains("tccutil")
            || lower.contains("screen")
            || lower.contains("recording")
    }
}
