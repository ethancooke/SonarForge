import Foundation

/// Computes the summed frequency response of a band set for display
/// (Chunk 5.2). Pure math over `BiquadCoefficients.magnitudeDB`; cascaded
/// filters multiply in linear magnitude, so their dB responses add.
public enum EQResponseCurve {

    /// Log-spaced sample frequencies for drawing, 20 Hz – 20 kHz by default.
    public static func logSpacedFrequencies(count: Int, from low: Double = 20, to high: Double = 20000) -> [Double] {
        guard count > 1 else { return [low] }
        let ratio = high / low
        return (0..<count).map { low * pow(ratio, Double($0) / Double(count - 1)) }
    }

    /// Precomputes unit-circle trig coordinates for a fixed frequency grid and sample rate.
    public static func precomputeTrig(frequencies: [Double], sampleRate: Double) -> [FrequencyTrigPoint] {
        frequencies.map { FrequencyTrigPoint(frequency: $0, sampleRate: sampleRate) }
    }

    /// Single-band response in dB at each precomputed frequency point.
    public static func responseDB(
        band: EQBand,
        sampleRate: Double,
        trigPoints: [FrequencyTrigPoint]
    ) -> [Double] {
        let coeff = BiquadCoefficients.forBand(band, sampleRate: sampleRate)
        return trigPoints.map { coeff.magnitudeDB(at: $0) }
    }

    /// Total response in dB (excluding preamp) across all bands at precomputed frequency points.
    public static func responseDB(
        bands: [EQBand],
        sampleRate: Double,
        trigPoints: [FrequencyTrigPoint]
    ) -> [Double] {
        guard !bands.isEmpty else { return [Double](repeating: 0, count: trigPoints.count) }
        let coefficients = bands.map { BiquadCoefficients.forBand($0, sampleRate: sampleRate) }
        return trigPoints.map { trig in
            coefficients.reduce(0.0) { $0 + $1.magnitudeDB(at: trig) }
        }
    }

    /// Total response in dB (excluding preamp — that is a flat offset shown on
    /// the fader, not a curve feature) at each frequency.
    public static func responseDB(bands: [EQBand], sampleRate: Double, frequencies: [Double]) -> [Double] {
        guard !bands.isEmpty else { return [Double](repeating: 0, count: frequencies.count) }
        let trigPoints = precomputeTrig(frequencies: frequencies, sampleRate: sampleRate)
        return responseDB(bands: bands, sampleRate: sampleRate, trigPoints: trigPoints)
    }
}
