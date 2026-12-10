import XCTest
@testable import SonarForge

final class EQResponseCurveTests: XCTestCase {

    func testLogSpacedFrequenciesSpanAndMonotonic() {
        let freqs = EQResponseCurve.logSpacedFrequencies(count: 160)
        XCTAssertEqual(freqs.count, 160)
        XCTAssertEqual(freqs.first!, 20, accuracy: 0.001)
        XCTAssertEqual(freqs.last!, 20000, accuracy: 0.1)
        XCTAssertTrue(zip(freqs, freqs.dropFirst()).allSatisfy { $0 < $1 })
        // Log spacing: equal ratios, not equal differences.
        let r1 = freqs[1] / freqs[0]
        let r2 = freqs[80] / freqs[79]
        XCTAssertEqual(r1, r2, accuracy: 1e-9)
    }

    func testEmptyBandsAreFlatZero() {
        let freqs = EQResponseCurve.logSpacedFrequencies(count: 32)
        let response = EQResponseCurve.responseDB(bands: [], sampleRate: 48000, frequencies: freqs)
        XCTAssertTrue(response.allSatisfy { $0 == 0 })
    }

    func testShelfResponseMatchesFilterAnalysis() {
        let bands = [EQBand(type: .lowShelf, frequency: 100, gain: 6, q: 0.707)]
        let response = EQResponseCurve.responseDB(bands: bands, sampleRate: 48000, frequencies: [20, 10000])
        XCTAssertEqual(response[0], 6.0, accuracy: 0.15, "low shelf plateau")
        XCTAssertEqual(response[1], 0.0, accuracy: 0.15, "unity far above the shelf")
    }

    func testCascadedBandsAddInDB() {
        let one = [EQBand(type: .peaking, frequency: 1000, gain: 4, q: 1.0)]
        let two = one + one
        let single = EQResponseCurve.responseDB(bands: one, sampleRate: 48000, frequencies: [1000])[0]
        let double = EQResponseCurve.responseDB(bands: two, sampleRate: 48000, frequencies: [1000])[0]
        XCTAssertEqual(double, single * 2, accuracy: 0.01, "dB responses of cascaded filters add")
    }

    func testPrecomputedTrigSingleBandSumMatchesMultiBandResponse() {
        let sampleRate = 48000.0
        let freqs = EQResponseCurve.logSpacedFrequencies(count: 160)
        let trigPoints = EQResponseCurve.precomputeTrig(frequencies: freqs, sampleRate: sampleRate)
        XCTAssertEqual(trigPoints.count, freqs.count)

        let bands = [
            EQBand(type: .highPass, frequency: 32, gain: 0, q: 0.707),
            EQBand(type: .lowShelf, frequency: 105, gain: 5.5, q: 0.71),
            EQBand(type: .peaking, frequency: 420, gain: -3.2, q: 1.8),
            EQBand(type: .notch, frequency: 1250, gain: 0, q: 6.0),
            EQBand(type: .peaking, frequency: 3400, gain: 4.1, q: 2.4),
            EQBand(type: .highShelf, frequency: 8500, gain: -2.5, q: 0.707),
            EQBand(type: .lowPass, frequency: 18500, gain: 0, q: 0.707)
        ]

        let multiBandFromFrequencies = EQResponseCurve.responseDB(
            bands: bands,
            sampleRate: sampleRate,
            frequencies: freqs
        )
        let multiBandFromTrig = EQResponseCurve.responseDB(
            bands: bands,
            sampleRate: sampleRate,
            trigPoints: trigPoints
        )

        var summedSingleBands = [Double](repeating: 0, count: freqs.count)
        for band in bands {
            let single = EQResponseCurve.responseDB(band: band, sampleRate: sampleRate, trigPoints: trigPoints)
            XCTAssertEqual(single.count, freqs.count)
            for i in 0..<single.count {
                summedSingleBands[i] += single[i]
            }
        }

        let coeffs = bands.map { BiquadCoefficients.forBand($0, sampleRate: sampleRate) }
        for i in 0..<freqs.count {
            let directAnalytical = coeffs.reduce(0.0) {
                $0 + $1.magnitudeDB(atFrequency: freqs[i], sampleRate: sampleRate)
            }
            XCTAssertEqual(summedSingleBands[i], multiBandFromFrequencies[i], accuracy: 1e-12)
            XCTAssertEqual(multiBandFromTrig[i], multiBandFromFrequencies[i], accuracy: 1e-12)
            XCTAssertEqual(summedSingleBands[i], directAnalytical, accuracy: 1e-12)
        }
    }
}
