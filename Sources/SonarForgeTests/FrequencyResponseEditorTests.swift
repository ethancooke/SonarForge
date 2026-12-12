import AppKit
import SwiftUI
import XCTest
@testable import SonarForge

/// Regression tests for graph editor mouse interactions (GitHub issue #4):
/// - Dragging a non-last band must select and move that band (not the last band).
/// - Clicking empty space must not switch to or move the last band.
/// - Double-clicking empty space must add a new band at that location.
/// - When bands overlap (e.g. clicking "+ Add Band" twice), dragging the dot
///   must move the currently selected band rather than always grabbing the last.
@MainActor
final class FrequencyResponseEditorTests: XCTestCase {

    private var tempDirectory: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!

    private let graphWidth: CGFloat = 600
    private let graphHeight: CGFloat = 300

    override func setUpWithError() throws {
        tempDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("FrequencyResponseEditorTests-\(UUID().uuidString)", isDirectory: true)
        suiteName = "FrequencyResponseEditorTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeModel() throws -> AppModel {
        let store = try ProfileStore(directory: tempDirectory, defaults: defaults)
        let pm = ProfileManager(store: store)
        let model = AppModel(audioEngine: EditorMockAudioEngine(), profileManager: pm)
        let profile = pm.create(name: "EditorTest")
        model.selectProfile(id: profile.id)
        return model
    }

    private func x(forFrequency frequency: Double) -> CGFloat {
        graphWidth * CGFloat(log(frequency / 20.0) / log(20000.0 / 20.0))
    }

    private func y(forDB db: Double) -> CGFloat {
        graphHeight * CGFloat(1.0 - (db - (-15.0)) / 30.0)
    }

    /// Hosts `FrequencyResponseEditor` in a borderless offscreen window so
    /// synthetic AppKit mouse events exercise the real SwiftUI gesture graph.
    private func withEditorHost(
        model: AppModel,
        initialSelection: UUID?,
        body: (EditorHarness) throws -> Void
    ) throws {
        let selection = SelectionBox(selected: initialSelection)
        let hostView = EditorHostView(model: model, selection: selection, width: graphWidth, height: graphHeight)
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: graphWidth, height: graphHeight),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let hosting = NSHostingView(rootView: hostView)
        hosting.frame = NSRect(x: 0, y: 0, width: graphWidth, height: graphHeight)
        window.contentView = hosting
        window.orderFront(nil)
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        let harness = EditorHarness(window: window, hosting: hosting, selection: selection)
        harness.pump(0.1)
        defer { window.orderOut(nil) }
        try body(harness)
    }

    func testDraggingNonLastBandMovesThatBandNotLast() throws {
        let model = try makeModel()
        let b0 = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 100, gain: 6, q: 1.0)))
        let b1 = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 1000, gain: 0, q: 1.0)))
        let b2 = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 5000, gain: -6, q: 1.0)))

        try withEditorHost(model: model, initialSelection: b1.id) { harness in
            // Drag unselected first band across two steps (verifies named
            // coordinate space and that selection/zIndex change mid-drag doesn't drop it).
            harness.drag(
                from: CGPoint(x: x(forFrequency: 100), y: y(forDB: 6)),
                through: CGPoint(x: x(forFrequency: 150), y: y(forDB: 7.5)),
                to: CGPoint(x: x(forFrequency: 200), y: y(forDB: 9))
            )

            XCTAssertEqual(harness.selection.selected, b0.id, "Dragging band 0 must select band 0, not the last band")
            XCTAssertEqual(model.currentProfile.bands[0].frequency, 200, accuracy: 8)
            XCTAssertEqual(model.currentProfile.bands[0].gain, 9, accuracy: 0.4)
            XCTAssertEqual(model.currentProfile.bands[1].frequency, 1000, accuracy: 0.01)
            XCTAssertEqual(model.currentProfile.bands[1].gain, 0, accuracy: 0.01)
            XCTAssertEqual(model.currentProfile.bands[2].frequency, 5000, accuracy: 0.01, "Last band must not move")
            XCTAssertEqual(model.currentProfile.bands[2].gain, -6, accuracy: 0.01, "Last band must not move")

            // Now drag middle band.
            harness.drag(
                from: CGPoint(x: x(forFrequency: 1000), y: y(forDB: 0)),
                to: CGPoint(x: x(forFrequency: 1500), y: y(forDB: 3))
            )
            XCTAssertEqual(harness.selection.selected, b1.id)
            XCTAssertEqual(model.currentProfile.bands[1].frequency, 1500, accuracy: 40)
            XCTAssertEqual(model.currentProfile.bands[1].gain, 3, accuracy: 0.4)
            XCTAssertEqual(model.currentProfile.bands[2].id, b2.id)
            XCTAssertEqual(model.currentProfile.bands[2].frequency, 5000, accuracy: 0.01)
            XCTAssertEqual(model.currentProfile.bands[2].gain, -6, accuracy: 0.01)
        }
    }

    func testClickingEmptySpaceDoesNotSwitchToOrMoveLastBand() throws {
        let model = try makeModel()
        _ = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 100, gain: 6, q: 1.0)))
        let b1 = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 1000, gain: 0, q: 1.0)))
        _ = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 5000, gain: -6, q: 1.0)))

        try withEditorHost(model: model, initialSelection: b1.id) { harness in
            harness.drag(
                from: CGPoint(x: x(forFrequency: 300), y: y(forDB: -8)),
                to: CGPoint(x: x(forFrequency: 350), y: y(forDB: -6))
            )

            XCTAssertEqual(harness.selection.selected, b1.id, "Empty-space click must not switch selection to last band")
            XCTAssertEqual(model.currentProfile.bands[0].frequency, 100, accuracy: 0.01)
            XCTAssertEqual(model.currentProfile.bands[1].frequency, 1000, accuracy: 0.01)
            XCTAssertEqual(model.currentProfile.bands[2].frequency, 5000, accuracy: 0.01)
            XCTAssertEqual(model.currentProfile.bands[2].gain, -6, accuracy: 0.01)
        }
    }

    func testDoubleClickingEmptySpaceAddsNewBandInsteadOfMovingLast() throws {
        let model = try makeModel()
        _ = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 100, gain: 6, q: 1.0)))
        let b1 = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 1000, gain: 0, q: 1.0)))
        let b2 = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 5000, gain: -6, q: 1.0)))

        try withEditorHost(model: model, initialSelection: b1.id) { harness in
            let point = CGPoint(x: x(forFrequency: 400), y: y(forDB: 8))
            harness.doubleClick(at: point)

            XCTAssertEqual(model.currentProfile.bands.count, 4, "Double-clicking empty space must add a band")
            XCTAssertEqual(model.currentProfile.bands[2].id, b2.id)
            XCTAssertEqual(model.currentProfile.bands[2].frequency, 5000, accuracy: 0.01, "Previous last band must stay put")
            XCTAssertEqual(model.currentProfile.bands[2].gain, -6, accuracy: 0.01)

            let added = model.currentProfile.bands[3]
            XCTAssertEqual(harness.selection.selected, added.id)
            XCTAssertEqual(added.frequency, 400, accuracy: 15)
            XCTAssertEqual(added.gain, 8, accuracy: 0.4)
        }
    }

    func testDraggingOverlappingBandsMovesSelectedBand() throws {
        let model = try makeModel()
        // Matches clicking "+ Add Band" twice: both default to 1000 Hz, 0 dB.
        let b0 = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 1000, gain: 0, q: 1.0)))
        let b1 = try XCTUnwrap(model.addBand(EQBand(type: .peaking, frequency: 1000, gain: 0, q: 1.0)))

        try withEditorHost(model: model, initialSelection: b0.id) { harness in
            harness.drag(
                from: CGPoint(x: x(forFrequency: 1000), y: y(forDB: 0)),
                to: CGPoint(x: x(forFrequency: 250), y: y(forDB: 6))
            )

            XCTAssertEqual(harness.selection.selected, b0.id, "Selected overlapping band must win hit-testing")
            XCTAssertEqual(model.currentProfile.bands[0].frequency, 250, accuracy: 10)
            XCTAssertEqual(model.currentProfile.bands[0].gain, 6, accuracy: 0.4)
            XCTAssertEqual(model.currentProfile.bands[1].id, b1.id)
            XCTAssertEqual(model.currentProfile.bands[1].frequency, 1000, accuracy: 0.01, "Unselected overlapping band must stay put")
            XCTAssertEqual(model.currentProfile.bands[1].gain, 0, accuracy: 0.01)
        }
    }
}

// MARK: - Test Harness

@MainActor
@Observable
private final class SelectionBox {
    var selected: UUID?
    init(selected: UUID?) { self.selected = selected }
}

private struct EditorHostView: View {
    let model: AppModel
    @Bindable var selection: SelectionBox
    @State private var hoveredBandID: UUID?
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        let bands = model.currentProfile.bands
        FrequencyGraphCanvas(
            selectedBandID: $selection.selected,
            hoveredBandID: $hoveredBandID,
            bands: bands,
            response: [],
            bandCurves: [],
            guideBand: nil,
            onNudgeGain: { _ in }
        )
        .environment(model)
        .frame(width: width, height: height)
    }
}

@MainActor
private final class EditorHarness {
    let window: NSWindow
    let hosting: NSView
    let selection: SelectionBox
    private var eventNumber = 1

    init(window: NSWindow, hosting: NSView, selection: SelectionBox) {
        self.window = window
        self.hosting = hosting
        self.selection = selection
    }

    func pump(_ seconds: TimeInterval = 0.03) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    private func windowPoint(for graphPoint: CGPoint) -> NSPoint {
        let local = hosting.isFlipped
            ? NSPoint(x: graphPoint.x, y: graphPoint.y)
            : NSPoint(x: graphPoint.x, y: hosting.bounds.height - graphPoint.y)
        return hosting.convert(local, to: nil)
    }

    func drag(from start: CGPoint, through mid: CGPoint? = nil, to end: CGPoint) {
        let pStart = windowPoint(for: start)
        let pEnd = windowPoint(for: end)
        let t = ProcessInfo.processInfo.systemUptime

        sendMouse(.leftMouseDown, at: pStart, timestamp: t, clickCount: 1)
        pump(0.02)
        if let mid {
            sendMouse(.leftMouseDragged, at: windowPoint(for: mid), timestamp: t + 0.02, clickCount: 1)
            pump(0.02)
        }
        if start != end {
            sendMouse(.leftMouseDragged, at: pEnd, timestamp: t + 0.04, clickCount: 1)
            pump(0.02)
        }
        sendMouse(.leftMouseUp, at: pEnd, timestamp: t + 0.06, clickCount: 1)
        pump(0.04)
    }

    func doubleClick(at point: CGPoint) {
        let wp = windowPoint(for: point)
        let t = ProcessInfo.processInfo.systemUptime
        sendMouse(.leftMouseDown, at: wp, timestamp: t, clickCount: 1)
        pump(0.01)
        sendMouse(.leftMouseUp, at: wp, timestamp: t + 0.01, clickCount: 1)
        pump(0.02)
        sendMouse(.leftMouseDown, at: wp, timestamp: t + 0.03, clickCount: 2)
        pump(0.01)
        sendMouse(.leftMouseUp, at: wp, timestamp: t + 0.04, clickCount: 2)
        pump(0.05)
    }

    private func sendMouse(_ type: NSEvent.EventType, at location: NSPoint, timestamp: TimeInterval, clickCount: Int) {
        eventNumber += 1
        guard let event = NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: timestamp,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: eventNumber,
            clickCount: clickCount,
            pressure: type == .leftMouseUp ? 0 : 1
        ) else {
            return
        }
        NSApp.sendEvent(event)
    }
}

private final class EditorMockAudioEngine: AudioEngineProtocol {
    var state: AudioEngineState = .idle
    var onStateChange: ((AudioEngineState) -> Void)?
    var onSpectrum: (([Float], [Float]) -> Void)?
    var onWaveform: ((WaveformSnapshot) -> Void)?
    func setSpectrumEnabled(_ enabled: Bool) {}
    func start() {}
    func stop() {}
    func setBypass(_ bypassed: Bool) {}
    func setPreamp(_ db: Double) {}
    func setOutputGain(_ db: Double) {}
    func setCrossfeedEnabled(_ enabled: Bool) {}
    func setCrossfeedAmount(_ amount: Double) {}
    func loadProfile(_ profile: EQProfile) {}
    func selectOutputDevice(uid: String?) {}
    func latestOutputPeakLinear() -> Float { 0 }
    func outputClipLatched() -> Bool { false }
    func clearOutputClipLatch() {}
    func inputActivity() -> AudioInputActivity { AudioInputActivity(renderCycles: 0, signalCycles: 0) }
}
