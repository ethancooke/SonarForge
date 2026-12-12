import XCTest
@testable import SonarForge

/// "Running but deaf" detection. Each test first asserts the state it relies
/// on was actually reached (no vacuous passes on a monitor stuck at `.unknown`).
final class InputSignalMonitorTests: XCTestCase {

    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    private func at(_ seconds: TimeInterval) -> Date { t0.addingTimeInterval(seconds) }

    /// Drives the monitor every 0.5 s from `from` to `to`, bumping counters
    /// per `step`, and returns the last status.
    private func run(_ monitor: inout InputSignalMonitor,
                     counters: inout AudioInputActivity,
                     from: TimeInterval, to: TimeInterval,
                     cycles: Bool = true, signal: Bool) -> InputSignalStatus {
        var status = InputSignalStatus.unknown
        var time = from
        while time <= to + 1e-9 {
            if cycles { counters.renderCycles &+= 47 }
            if signal { counters.signalCycles &+= 47 }
            status = monitor.observe(counters, now: at(time))
            time += 0.5
        }
        return status
    }

    func testFirstSnapshotIsBaselineOnly() {
        var monitor = InputSignalMonitor(now: t0)
        // Large cumulative counters from a previous engine run must not read as signal.
        let status = monitor.observe(AudioInputActivity(renderCycles: 9_999, signalCycles: 9_999), now: t0)
        XCTAssertEqual(status, .unknown)
    }

    func testCyclesWithoutSignalBecomeNeverReceivedAfterThreshold() {
        var monitor = InputSignalMonitor(now: t0)
        var counters = AudioInputActivity(renderCycles: 0, signalCycles: 0)
        _ = monitor.observe(counters, now: t0)

        let early = run(&monitor, counters: &counters, from: 0.5,
                        to: InputSignalMonitor.neverReceivedAfter - 0.5, signal: false)
        XCTAssertEqual(early, .unknown, "must not warn before the grace period")

        let late = run(&monitor, counters: &counters, from: InputSignalMonitor.neverReceivedAfter,
                       to: InputSignalMonitor.neverReceivedAfter + 1, signal: false)
        XCTAssertEqual(late, .neverReceived)
    }

    func testSignalArrivalClearsWarningAndPauseIsOnlyQuiet() {
        var monitor = InputSignalMonitor(now: t0)
        var counters = AudioInputActivity(renderCycles: 0, signalCycles: 0)
        _ = monitor.observe(counters, now: t0)

        let deaf = run(&monitor, counters: &counters, from: 0.5, to: 8, signal: false)
        XCTAssertEqual(deaf, .neverReceived, "precondition: warning state reached")

        let playing = run(&monitor, counters: &counters, from: 8.5, to: 10, signal: true)
        XCTAssertEqual(playing, .receiving)

        // Pausing playback after audio was heard is normal: quiet, never the
        // permission warning again for this run.
        let paused = run(&monitor, counters: &counters, from: 10.5, to: 30, signal: false)
        XCTAssertEqual(paused, .quiet)
    }

    func testFrozenRenderCounterIsStalled() {
        var monitor = InputSignalMonitor(now: t0)
        var counters = AudioInputActivity(renderCycles: 0, signalCycles: 0)
        _ = monitor.observe(counters, now: t0)

        let healthy = run(&monitor, counters: &counters, from: 0.5, to: 2, signal: true)
        XCTAssertEqual(healthy, .receiving, "precondition: audio was flowing")

        let frozen = run(&monitor, counters: &counters, from: 2.5,
                         to: 2 + InputSignalMonitor.stalledAfter, cycles: false, signal: false)
        XCTAssertEqual(frozen, .stalled)

        let recovered = run(&monitor, counters: &counters, from: 6, to: 6.5, signal: true)
        XCTAssertEqual(recovered, .receiving)
    }

    func testResetForgetsPreviousRun() {
        var monitor = InputSignalMonitor(now: t0)
        var counters = AudioInputActivity(renderCycles: 0, signalCycles: 0)
        _ = monitor.observe(counters, now: t0)
        XCTAssertEqual(run(&monitor, counters: &counters, from: 0.5, to: 2, signal: true), .receiving)

        // New engine run: previous signal must not mask a deaf restart.
        monitor.reset(now: at(10))
        XCTAssertEqual(monitor.observe(counters, now: at(10)), .unknown)
        let status = run(&monitor, counters: &counters, from: 10.5, to: 17, signal: false)
        XCTAssertEqual(status, .neverReceived)
    }

    func testCounterWraparoundStillCountsAsAdvance() {
        var monitor = InputSignalMonitor(now: t0)
        _ = monitor.observe(AudioInputActivity(renderCycles: .max, signalCycles: .max), now: t0)
        let status = monitor.observe(AudioInputActivity(renderCycles: 3, signalCycles: 3), now: at(0.5))
        XCTAssertEqual(status, .receiving)
    }
}
