import Foundation

/// Derived brew facts shown on the Brew screen (dose / ratio / peak pressure).
public struct BrewFacts: Equatable, Sendable {
    public let dose: Double?
    public let ratio: Double?
    public let peakBar: Double?

    public init(doseGrams: Double, weight: Double, peakBar: Double?) {
        self.dose = doseGrams > 0 ? doseGrams : nil
        self.ratio = (doseGrams > 0 && weight > 0) ? weight / doseGrams : nil
        self.peakBar = peakBar
    }

    public init(doseGrams: Double, metrics: ShotMetrics) {
        self.init(doseGrams: doseGrams, weight: metrics.finalWeight, peakBar: metrics.peakPressure)
    }
}
