import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var appModel
    @State private var showingProfileLibrary = false
    @State private var showingAutoEQImport = false
    @State private var selectedBandID: UUID?
    @State private var dropErrorMessage: String?
    /// Band sidebar visibility (persisted).
    @AppStorage("showBandsPanel") private var showBandsPanel = true

    var body: some View {
        @Bindable var model = appModel

        HSplitView {
            // Left / main canvas-first editor area
            VStack(spacing: 10) {
                // On-demand status banner (idle / starting / failed / no-input).
                // Collapses to zero height when the engine is running normally.
                EngineStatusBanner()
                    .padding(.horizontal)

                // Single combined control bar above the graph:
                // Profile + Bypass + A/B on the left, visualizer controls on the right.
                // ViewThatFits adapts smoothly as the Bands sidebar opens or the window narrows,
                // preventing horizontal overflow/clipping inside HSplitView.
                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            ProfileControlStrip(
                                compact: false,
                                selectedBandID: $selectedBandID,
                                showingAutoEQImport: $showingAutoEQImport,
                                showingProfileLibrary: $showingProfileLibrary
                            )
                            Spacer(minLength: 8)
                            VisualizerControlStrip(compact: false)
                        }

                        HStack(spacing: 6) {
                            ProfileControlStrip(
                                compact: true,
                                selectedBandID: $selectedBandID,
                                showingAutoEQImport: $showingAutoEQImport,
                                showingProfileLibrary: $showingProfileLibrary
                            )
                            Spacer(minLength: 6)
                            VisualizerControlStrip(compact: true)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                ProfileControlStrip(
                                    compact: true,
                                    selectedBandID: $selectedBandID,
                                    showingAutoEQImport: $showingAutoEQImport,
                                    showingProfileLibrary: $showingProfileLibrary
                                )
                                Spacer(minLength: 0)
                            }
                            HStack(spacing: 6) {
                                VisualizerControlStrip(compact: false)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    ProfileMetadataStrip()
                }
                .padding(.horizontal)

                // Hero EQ + spectrum canvas: fills all remaining vertical space.
                FrequencyPane(selectedBandID: $selectedBandID)
                    .padding(.horizontal)

                // Compact 2-column footer: isolated leaves so slider drags never
                // re-render the canvas, toolbar, or band list.
                HStack(alignment: .top, spacing: 12) {
                    GainStagingPanel()
                        .frame(minWidth: 195, maxWidth: .infinity)
                    CrossfeedPanel()
                        .frame(minWidth: 155, idealWidth: 240, maxWidth: 340)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
            .padding(.top, 8)
            // Lower than the content's natural width on purpose so HSplitView
            // compresses gracefully rather than clipping on narrow windows.
            .frame(minWidth: 440)

            // Right sidebar — numeric band editor. AppKit split panes are
            // independent layout worlds, keeping sidebar toggles smooth.
            if showBandsPanel {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Bands")
                        .font(.headline)
                        .padding(.top, 4)

                    BandListEditor(selectedBandID: $selectedBandID)

                    HStack {
                        Button("+ Add Band") {
                            if let added = appModel.addBand(EQBand(type: .peaking, frequency: 1000, gain: 0, q: 1.0)) {
                                selectedBandID = added.id
                            }
                        }
                        .disabled(appModel.currentProfile.bands.count >= RealtimeParametricEQ.maxBands)
                        .help(appModel.currentProfile.bands.count >= RealtimeParametricEQ.maxBands
                              ? "Maximum of \(RealtimeParametricEQ.maxBands) bands reached"
                              : "Add a peaking EQ band at 1 kHz")
                        Spacer()
                    }
                    .padding(.bottom, 8)
                }
                .padding(.horizontal, 12)
                .frame(width: 356)
            }
        }
        .navigationTitle("SonarForge")
        .toolbar {
            ToolbarItem(placement: .principal) {
                EngineToolbarControls()
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showingProfileLibrary = true
                } label: {
                    Label("Profiles", systemImage: "list.bullet")
                }
                .help("Manage profiles (create, rename, import, export)")

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) { showBandsPanel.toggle() }
                } label: {
                    Label("Bands", systemImage: "sidebar.trailing")
                }
                .help(showBandsPanel ? "Hide the bands panel" : "Show the bands panel")
                .accessibilityLabel(showBandsPanel ? "Hide bands panel" : "Show bands panel")
            }
        }
        .sheet(isPresented: $showingProfileLibrary) {
            ProfileLibraryView()
        }
        .sheet(isPresented: $showingAutoEQImport) {
            AutoEQImportView()
        }
        .sheet(isPresented: $model.showingShortcutsHelp) {
            ShortcutsHelpView()
        }
        .sheet(isPresented: $model.showingWelcome) {
            WelcomeView()
        }
        .sheet(isPresented: $model.showingTroubleshooting) {
            TroubleshootingView()
        }
        // Drop profile files anywhere on the window. Native profile JSON imports
        // directly; other text files fall back to the AutoEQ parser.
        .dropDestination(for: URL.self) { urls, _ in
            handleDroppedFiles(urls)
            return true
        }
        .alert("Import Problem", isPresented: Binding(
            get: { dropErrorMessage != nil },
            set: { if !$0 { dropErrorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { dropErrorMessage = nil }
        } message: {
            Text(dropErrorMessage ?? "")
        }
        .alert("Couldn’t Save Profile", isPresented: Binding(
            get: { appModel.profileSaveError != nil },
            set: { if !$0 { appModel.clearProfileSaveError() } }
        )) {
            Button("OK", role: .cancel) { appModel.clearProfileSaveError() }
        } message: {
            Text(appModel.profileSaveError
                  ?? "Your last edit could not be written to disk.")
        }
        .onAppear {
            // Docs/marketing: in-process capture (no Screen Recording TCC).
            WindowSnapshot.scheduleExportIfRequested()
        }
    }

    private func handleDroppedFiles(_ urls: [URL]) {
        var failures: [String] = []
        for url in urls {
            // 1. Native profile JSON.
            if (try? appModel.importProfile(from: url)) != nil { continue }
            // 2. AutoEQ text (ParametricEQ.txt / GraphicEQ.txt or pasted-to-file).
            if let text = try? String(contentsOf: url, encoding: .utf8),
               let result = try? AutoEQImporter.parse(text), !result.bands.isEmpty {
                let name = AutoEQImportView.suggestedName(fromFileName: url.deletingPathExtension().lastPathComponent)
                appModel.importAutoEQ(result, name: name.isEmpty ? "Imported Profile" : name, measuredBy: "")
                continue
            }
            failures.append(url.lastPathComponent)
        }
        if !failures.isEmpty {
            dropErrorMessage = "Could not import: \(failures.joined(separator: ", ")). Files must be SonarForge profile JSON or AutoEQ text."
        }
    }
}

/// Primary listening controls on the left of the graph header:
/// Profile picker (with secondary actions tucked inside), Bypass, and A/B.
struct ProfileControlStrip: View {
    @Environment(AppModel.self) private var appModel
    let compact: Bool
    @Binding var selectedBandID: UUID?
    @Binding var showingAutoEQImport: Bool
    @Binding var showingProfileLibrary: Bool

    private var isFactoryModified: Bool {
        appModel.currentProfile.isFactory
            && appModel.profileManager.isFactoryModified(appModel.currentProfile.id)
    }

    var body: some View {
        HStack(spacing: compact ? 6 : 8) {
            Menu {
                ForEach(appModel.profileManager.profiles) { profile in
                    Button {
                        appModel.selectProfile(id: profile.id)
                    } label: {
                        if profile.id == appModel.profileManager.activeProfileID {
                            Label(profile.name, systemImage: "checkmark")
                        } else {
                            Text(profile.name)
                        }
                    }
                }
                Divider()
                if isFactoryModified {
                    Button("Reset Preset to Default") {
                        appModel.resetFactoryPreset(id: appModel.currentProfile.id)
                    }
                }
                Button("Reset to Flat") {
                    selectedBandID = nil
                    if appModel.profileManager.profiles.contains(where: { $0.id == FactoryPresetID.flat }) {
                        appModel.selectProfile(id: FactoryPresetID.flat)
                    } else {
                        appModel.loadProfile(.flat)
                    }
                }
                Divider()
                Button("Import AutoEQ…") { showingAutoEQImport = true }
                Button("Manage Profiles…") { showingProfileLibrary = true }
            } label: {
                Text(appModel.currentProfile.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: compact ? 112 : 168, alignment: .leading)
            }
            .fixedSize()
            .accessibilityLabel("Active profile: \(appModel.currentProfile.name)")
            .help("Switch the active EQ profile, reset to Flat, or import from AutoEQ.")

            if appModel.currentProfile.isFactory {
                Image(systemName: "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Built-in factory preset")
                    .accessibilityLabel("Built-in preset")
            }

            if isFactoryModified {
                Button("Reset") {
                    appModel.resetFactoryPreset(id: appModel.currentProfile.id)
                }
                .font(.caption)
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help("Restore this built-in preset to its shipped default")
            }

            bypassButton

            Picker("A/B compare", selection: Binding(
                get: { appModel.showingB },
                set: { showB in if showB != appModel.showingB { appModel.swapAB() } }
            )) {
                Text("A").tag(false)
                Text("B").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .help("Compare two profiles by ear. Pick a profile while on A, "
                  + "switch to B and pick another, then toggle A/B to compare.")
        }
    }

    @ViewBuilder
    private var bypassButton: some View {
        let helpCopy = "Plays unprocessed system audio — no EQ, crossfeed, or gain trim. "
            + "On voice/video calls over speakers, stop the engine to restore echo cancellation."
        if appModel.isBypassed {
            Button("Bypass") {
                appModel.toggleBypass()
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .fixedSize()
            .help(helpCopy)
            .accessibilityLabel("Bypass")
            .accessibilityValue("On")
        } else {
            Button("Bypass") {
                appModel.toggleBypass()
            }
            .buttonStyle(.bordered)
            .fixedSize()
            .help(helpCopy)
            .accessibilityLabel("Bypass")
            .accessibilityValue("Off")
        }
    }
}

/// Mandatory AutoEQ attribution (D-006) and optional profile notes directly
/// above the graph. Renders nothing when a profile has neither.
struct ProfileMetadataStrip: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let attribution = appModel.currentProfile.sourceAttribution
        let notes = appModel.currentProfile.notes
        if attribution != nil || notes != nil {
            VStack(alignment: .leading, spacing: 2) {
                if let attribution {
                    Label(attribution, systemImage: "person.text.rectangle")
                        .font(.caption)
                        .foregroundStyle(.primary.opacity(0.78))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(attribution)
                }
                if let notes {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(notes)
                }
            }
        }
    }
}

/// Right-hand controls of the graph header: master visualization switch, mode
/// picker, and detached visualizer pop-out. Isolated from profile/gain state.
struct VisualizerControlStrip: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.openWindow) private var openWindow
    @AppStorage("visualizationStyle") private var styleRaw = VisualizationStyle.curve.rawValue
    let compact: Bool

    var body: some View {
        @Bindable var model = appModel
        let vizOn = model.visualizationsEnabled
        let currentStyle = VisualizationStyle.resolved(styleRaw)

        HStack(spacing: compact ? 4 : 6) {
            Toggle(isOn: $model.visualizationsEnabled) {
                Image(systemName: vizOn ? "eye" : "eye.slash")
            }
            .toggleStyle(.button)
            .accessibilityLabel(vizOn ? "Visualizations on" : "Visualizations off")
            .help(vizOn
                  ? "Turn off spectrum analysis and all visualizers to save CPU and battery. EQ audio is unaffected."
                  : "Turn on spectrum analysis and visualizers.")

            Menu {
                ForEach(VisualizationStyle.menuCases) { option in
                    Button {
                        styleRaw = option.rawValue
                    } label: {
                        if option == currentStyle {
                            Label(option.displayName, systemImage: "checkmark")
                        } else {
                            Label(option.displayName, systemImage: option.systemImage)
                        }
                    }
                }
            } label: {
                Label(compact ? currentStyle.shortDisplayName : currentStyle.displayName,
                      systemImage: currentStyle.systemImage)
                    .lineLimit(1)
            }
            .fixedSize()
            .disabled(!vizOn)
            .accessibilityLabel("Visualization: \(currentStyle.displayName)")
            .help(vizOn ? "Choose how to visualize the playing audio" : "Enable visualizations to change mode")

            Button {
                openWindow(id: "visualizer")
            } label: {
                Image(systemName: "rectangle.portrait.and.arrow.right")
            }
            .disabled(!vizOn)
            .accessibilityLabel("Pop out visualizer")
            .help(vizOn
                  ? "Open a detached visualizer window (supports fullscreen)"
                  : "Enable visualizations to pop out the visualizer window")
        }
    }
}

/// Shared card surface for the 2-column footer modules.
private struct FooterCard<Header: View, Content: View>: View {
    let title: String
    @ViewBuilder let headerTrailing: () -> Header
    @ViewBuilder let content: () -> Content

    init(
        _ title: String,
        @ViewBuilder headerTrailing: @escaping () -> Header = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.headerTrailing = headerTrailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                headerTrailing()
            }
            content()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            Color(nsColor: .controlBackgroundColor).opacity(0.6),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

/// Gain sliders in their own observation leaf so dragging preamp/output does
/// not re-evaluate ContentView (profile chrome, visualizer host, band list).
/// Both sliders use local `@State` while dragging (same pattern as crossfeed):
/// live DSP + model during the gesture; preamp profile JSON commit once on release.
struct GainStagingPanel: View {
    @Environment(AppModel.self) private var appModel
    @State private var preamp: Double = 0
    @State private var outputGain: Double = 0
    @State private var isDraggingPreamp = false
    @State private var isDraggingOutput = false

    var body: some View {
        FooterCard("Gain Staging") {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                GridRow {
                    Text("Preamp")
                        .font(.callout)
                        .gridColumnAlignment(.trailing)
                    Slider(
                        value: $preamp,
                        in: -12...12,
                        step: 0.1,
                        onEditingChanged: { editing in
                            isDraggingPreamp = editing
                            if !editing {
                                appModel.setPreamp(preamp, persist: true)
                            }
                        }
                    ) {
                        Text("Preamp")
                    }
                    .labelsHidden()
                    .frame(minWidth: 50, maxWidth: .infinity)
                    .accessibilityLabel("Preamp")
                    .accessibilityValue(String(format: "%+.1f decibels", preamp))
                    .help("Pre-EQ gain. Lower this to create headroom — "
                        + "AutoEQ profiles typically use a negative preamp to offset boosted bands. "
                        + "Saved with the active profile.")
                    .onChange(of: preamp) { _, newValue in
                        appModel.setPreamp(newValue, persist: false)
                    }
                    Text(String(format: "%+.1f dB", preamp))
                        .font(.callout)
                        .monospacedDigit()
                        .frame(width: 58, alignment: .trailing)
                        .accessibilityHidden(true)
                }
                GridRow {
                    Text("Output")
                        .font(.callout)
                        .gridColumnAlignment(.trailing)
                    Slider(
                        value: $outputGain,
                        in: -12...12,
                        step: 0.1,
                        onEditingChanged: { editing in
                            isDraggingOutput = editing
                            if !editing {
                                appModel.setOutputGain(outputGain)
                            }
                        }
                    ) {
                        Text("Output Gain")
                    }
                    .labelsHidden()
                    .frame(minWidth: 50, maxWidth: .infinity)
                    .accessibilityLabel("Output gain")
                    .accessibilityValue(String(format: "%+.1f decibels", outputGain))
                    .help("Master volume trim applied after the EQ, before the output device. "
                        + "Session-only — not stored in the profile.")
                    .onChange(of: outputGain) { _, newValue in
                        appModel.setOutputGain(newValue)
                    }
                    Text(String(format: "%+.1f dB", outputGain))
                        .font(.callout)
                        .monospacedDigit()
                        .frame(width: 58, alignment: .trailing)
                        .accessibilityHidden(true)
                }
                GridRow {
                    Text("Level")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .gridColumnAlignment(.trailing)
                    OutputLevelMeter()
                        .frame(minWidth: 50, maxWidth: .infinity)
                        .frame(height: 9)
                    OutputClipBadge()
                        .frame(width: 58, alignment: .trailing)
                }
            }
        }
        .onAppear {
            preamp = appModel.preampDB
            outputGain = appModel.outputGainDB
            appModel.outputMeterVisible = true
        }
        .onDisappear { appModel.outputMeterVisible = false }
        .onChange(of: appModel.currentProfile.id) { _, _ in
            preamp = appModel.preampDB
        }
        .onChange(of: appModel.preampDB) { _, newValue in
            if !isDraggingPreamp { preamp = newValue }
        }
        .onChange(of: appModel.outputGainDB) { _, newValue in
            if !isDraggingOutput { outputGain = newValue }
        }
    }
}

/// Post-gain sample-peak bar (−60…0 dBFS) with peak-hold. Digital full scale only.
struct OutputLevelMeter: View {
    @Environment(AppModel.self) private var appModel

    private var floor: Float { AppModel.outputMeterFloorDBFS }

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            let instant = levelFraction(appModel.outputPeakDBFS)
            let hold = levelFraction(appModel.outputPeakHoldDBFS)
            let fillWidth = max(2, width * CGFloat(instant))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color(nsColor: .controlBackgroundColor))
                // Gradient is fixed to the *full* track (−60…0 dBFS), then masked
                // to the fill width. If we filled a short bar with the same
                // gradient, mid levels would show red at the tip (wrong).
                Capsule()
                    .fill(meterGradient)
                    .frame(width: width)
                    .mask(alignment: .leading) {
                        Rectangle()
                            .frame(width: fillWidth, height: height)
                    }
                // Peak-hold tick
                Capsule()
                    .fill(appModel.outputClipActive ? Color.red : Color.primary.opacity(0.85))
                    .frame(width: 1.5, height: height)
                    .offset(x: max(0, width * CGFloat(hold) - 0.75))
            }
        }
        // GeometryReader expands greedily; parent sets a fixed short height.
        .frame(maxHeight: 9)
        .help("Sample-peak of SonarForge’s output after EQ and gain (0 dBFS = digital full scale). "
            + "Does not measure amp, Bluetooth, or speaker clipping. Brief overs often sound subtle.")
        .accessibilityElement()
        .accessibilityLabel("Output level")
        .accessibilityValue(accessibilityValue)
    }

    /// Full-track colors: green through most of the range, yellow near −6 dBFS, red at 0.
    private var meterGradient: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .green, location: 0),
                .init(color: .green, location: 0.75),   // up to ~−15 dBFS
                .init(color: .yellow, location: 0.90),  // ~−6 dBFS
                .init(color: .red, location: 1.0),      // 0 dBFS
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func levelFraction(_ db: Float) -> Float {
        let clamped = min(max(db, floor), 0)
        return (clamped - floor) / (0 - floor)
    }

    private var accessibilityValue: String {
        if appModel.outputClipActive {
            return "clipping, peak \(String(format: "%.1f", appModel.outputPeakHoldDBFS)) dBFS"
        }
        if !appModel.isProcessing {
            return "engine off"
        }
        return "\(String(format: "%.1f", appModel.outputPeakDBFS)) dBFS, hold \(String(format: "%.1f", appModel.outputPeakHoldDBFS))"
    }
}

/// Sticky CLIP badge when any output sample reached digital full scale.
struct OutputClipBadge: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        Button {
            appModel.clearOutputClipIndicator()
        } label: {
            Text(appModel.outputClipActive ? "CLIP" : "—")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(appModel.outputClipActive ? Color.white : Color.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 1)
                .background(
                    Capsule()
                        .fill(appModel.outputClipActive ? Color.red : Color.clear)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(appModel.outputClipActive ? Color.red : Color.secondary.opacity(0.35))
                )
        }
        .buttonStyle(.plain)
        .disabled(!appModel.outputClipActive)
        .help(appModel.outputClipActive
              ? "Output hit digital full scale (0 dBFS). Lower preamp or band gains. Click to clear."
              : "Digital clip indicator — lights when SonarForge’s output reaches 0 dBFS.")
        .accessibilityLabel(appModel.outputClipActive ? "Output clipping" : "No digital clip")
        .accessibilityHint(appModel.outputClipActive ? "Click to clear the clip indicator" : "")
    }
}

/// Crossfeed controls. Amount uses local `@State` while dragging so continuous
/// updates only hit the audio engine — not `currentProfile` / the whole window.
struct CrossfeedPanel: View {
    @Environment(AppModel.self) private var appModel
    @State private var amount: Double = 0
    @State private var isDragging = false

    var body: some View {
        let enabled = appModel.currentProfile.crossfeedEnabled
        FooterCard("Crossfeed") {
            Toggle(isOn: Binding(
                get: { appModel.currentProfile.crossfeedEnabled },
                set: { appModel.setCrossfeedEnabled($0) }
            )) {
                Text("Enable crossfeed")
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
            .accessibilityLabel("Enable crossfeed")
            .help("Blends each channel's lower frequencies into the opposite ear, "
                + "like speakers in a room — pulls hard-panned mixes out of your head. "
                + "Highs keep full stereo separation. Saved per profile.")
        } content: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Amount")
                        .font(.callout)
                        .foregroundStyle(enabled ? .primary : .secondary)
                    Slider(
                        value: $amount,
                        in: 0...1,
                        step: 0.01,
                        onEditingChanged: { editing in
                            isDragging = editing
                            if !editing {
                                appModel.setCrossfeedAmount(amount, persist: true)
                            }
                        }
                    ) {
                        Text("Crossfeed Amount")
                    }
                    .labelsHidden()
                    .frame(minWidth: 45, maxWidth: .infinity)
                    .disabled(!enabled)
                    .accessibilityLabel("Crossfeed amount")
                    .accessibilityValue("\(Int((amount * 100).rounded())) percent")
                    .help(enabled
                          ? "Wider = more blend (more speaker-like). The default sits at a natural, moderate position."
                          : "Enable crossfeed above to adjust stereo blend amount.")
                    .onChange(of: amount) { _, newValue in
                        // Live DSP only while dragging / scrubbing — no profile write.
                        appModel.setCrossfeedAmount(newValue, persist: false)
                    }
                    Text("\(Int((amount * 100).rounded()))%")
                        .font(.callout)
                        .monospacedDigit()
                        .frame(width: 38, alignment: .trailing)
                        .foregroundStyle(enabled ? .primary : .secondary)
                        .accessibilityHidden(true)
                }

                Text("Speaker-like stereo blend for headphones")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
            }
        }
        .onAppear { amount = appModel.currentProfile.crossfeedAmount }
        .onChange(of: appModel.currentProfile.id) { _, _ in
            amount = appModel.currentProfile.crossfeedAmount
        }
        .onChange(of: appModel.currentProfile.crossfeedAmount) { _, newValue in
            if !isDragging { amount = newValue }
        }
    }
}

/// Frequency-response & visualizer canvas host, observation-isolated so
/// visualization mode switches re-render only this subtree — never the band
/// list, gain sliders, or toolbar.
struct FrequencyPane: View {
    @Binding var selectedBandID: UUID?
    @Environment(AppModel.self) private var appModel
    @AppStorage("visualizationStyle") private var styleRaw = VisualizationStyle.curve.rawValue

    var body: some View {
        let style = VisualizationStyle.resolved(styleRaw)
        let vizOn = appModel.visualizationsEnabled

        content(for: style, visualizationsEnabled: vizOn)
            .frame(minHeight: 280, maxHeight: .infinity)
            // Visibility only requests analysis; AppModel also requires
            // visualizationsEnabled (master battery/CPU switch).
            .onAppear {
                migrateHiddenVisualizationStyle()
                appModel.spectrumViewVisible = true
            }
            .onDisappear { appModel.spectrumViewVisible = false }
            .onChange(of: styleRaw) { _, _ in migrateHiddenVisualizationStyle() }
    }

    /// If AppStorage still points at a tucked-away style, snap to bars.
    private func migrateHiddenVisualizationStyle() {
        if let stored = VisualizationStyle(rawValue: styleRaw), !stored.isListedInMenu {
            styleRaw = VisualizationStyle.bars.rawValue
        }
    }

    @ViewBuilder
    private func content(for style: VisualizationStyle, visualizationsEnabled: Bool) -> some View {
        if !visualizationsEnabled {
            // EQ editor only — no spectrum overlay, no display-link visualizers.
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor))
                FrequencyResponseEditor(selectedBandID: $selectedBandID)
                    .padding(6)
            }
        } else if style == .curve {
            // Live pre + post spectrum traces behind the graphical EQ editor.
            ZStack {
                SpectrumSection()
                FrequencyResponseEditor(selectedBandID: $selectedBandID)
                    .padding(6)
            }
        } else {
            VisualizerStage(style: style)
        }
    }
}

/// Numeric band editor rows: type, frequency, gain, Q, delete. Edits flow
/// through AppModel.updateBand → engine + persistence.
struct BandListEditor: View {
    @Environment(AppModel.self) private var appModel
    @Binding var selectedBandID: UUID?

    var body: some View {
        // Column headers once, instead of cramped per-row unit labels.
        HStack(spacing: 5) {
            Text("Type").frame(width: 102, alignment: .leading)
            Text("Hz").frame(width: 58, alignment: .center)
            Text("dB").frame(width: 46, alignment: .center)
            Text("Q").frame(width: 46, alignment: .center)
            Spacer(minLength: 4)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .accessibilityHidden(true)

        // ScrollView + LazyVStack, deliberately not List: the AppKit-backed
        // List re-measures expensively on every window layout pass, which made
        // unrelated toggles feel laggy (sizeThatFits dominated the profile).
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(Array(appModel.currentProfile.bands.enumerated()), id: \.element.id) { index, band in
                    row(index: index, band: band)
                        .padding(.vertical, 3)
                        .padding(.leading, 10)
                        .padding(.trailing, 8)
                        .background(
                            selectedBandID == band.id ? BandPalette.color(forFrequency: band.frequency).opacity(0.14) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 5)
                        )
                        .overlay(alignment: .leading) {
                            // Color tag tying the row to its graph footprint + handle.
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(BandPalette.color(forFrequency: band.frequency))
                                .frame(width: 3)
                                .padding(.vertical, 4)
                                .padding(.leading, 2)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { selectedBandID = band.id }
                }
                if appModel.currentProfile.bands.isEmpty {
                    Text("No bands — double-click the curve area or use + Add Band")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                        .padding(.top, 8)
                }
            }
        }
    }

    @ViewBuilder
    private func row(index: Int, band: EQBand) -> some View {
        let gainUnused = band.type == .lowPass || band.type == .highPass || band.type == .notch
        HStack(spacing: 5) {
            // Units live in the column header row above the list — inline unit
            // labels wrapped vertically at this width and read as clutter.
            Picker("", selection: binding(index, \.type)) {
                ForEach(FilterType.allCases, id: \.self) { type in
                    Text(type.displayName).tag(type)
                }
            }
            .labelsHidden()
            .frame(width: 102)
            .accessibilityLabel("Band \(index + 1) filter type")

            bandNumericField(
                "Hz",
                value: binding(index, \.frequency),
                format: .number.precision(.fractionLength(0)),
                width: 58,
                accessibilityLabel: "Band \(index + 1) frequency in hertz"
            )

            bandNumericField(
                "dB",
                value: binding(index, \.gain),
                format: .number.precision(.fractionLength(1)),
                width: 46,
                accessibilityLabel: "Band \(index + 1) gain in decibels"
            )
            .disabled(gainUnused)
            .help(gainUnused ? "\(band.type.displayName) filters don't use gain" : "Band gain in dB")

            bandNumericField(
                "Q",
                value: binding(index, \.q),
                format: .number.precision(.fractionLength(2)),
                width: 46,
                accessibilityLabel: "Band \(index + 1) Q factor"
            )

            Spacer(minLength: 4)

            Button {
                if selectedBandID == band.id { selectedBandID = nil }
                appModel.removeBand(at: index)
            } label: {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help("Remove band")
            .accessibilityLabel("Remove band \(index + 1)")
        }
        .font(.callout)
    }

    /// Compact numeric field for the band sidebar.
    /// Avoids system `.roundedBorder` chrome (bright silver outlines in dark mode
    /// that also rasterize poorly in marketing snapshots).
    private func bandNumericField<F: ParseableFormatStyle>(
        _ title: String,
        value: Binding<F.FormatInput>,
        format: F,
        width: CGFloat,
        accessibilityLabel: String
    ) -> some View where F.FormatOutput == String {
        TextField(title, value: value, format: format)
            .textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .frame(width: width)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
            )
            .accessibilityLabel(accessibilityLabel)
    }

    /// Field binding that routes edits through AppModel (engine + persistence).
    private func binding<T>(_ index: Int, _ keyPath: WritableKeyPath<EQBand, T>) -> Binding<T> {
        Binding(
            get: {
                guard appModel.currentProfile.bands.indices.contains(index) else {
                    return EQBand()[keyPath: keyPath]
                }
                return appModel.currentProfile.bands[index][keyPath: keyPath]
            },
            set: { newValue in
                guard appModel.currentProfile.bands.indices.contains(index) else { return }
                var band = appModel.currentProfile.bands[index]
                band[keyPath: keyPath] = newValue
                appModel.updateBand(at: index, band)
            }
        )
    }
}

/// Host for the pre/post spectrum behind the EQ curve.
/// Traces are feed-driven (CVDisplayLink); this view only observes engine
/// run-state for the idle caption — not the 20 Hz level arrays.
struct SpectrumSection: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .controlBackgroundColor))
            SpectrumView()
                .padding(6)
            if !appModel.isProcessing {
                Text("Start the engine to see the spectrum")
                    .foregroundStyle(.secondary)
            }
        }
        // Analysis enable/disable is owned by the enclosing FrequencyPane so it
        // stays on across visualization-mode switches (this view unmounts when
        // a non-curve mode is selected).
    }
}
