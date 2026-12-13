import XCTest
@testable import CaffeineKit

final class BrewFactsTests: XCTestCase {
    func testRatioAndDose() {
        let f = BrewFacts(doseGrams: 18, weight: 36, peakBar: 9)
        XCTAssertEqual(f.dose, 18)
        XCTAssertEqual(f.ratio, 2.0)
    }
    func testUnknownDose() {
        let f = BrewFacts(doseGrams: 0, weight: 36, peakBar: nil)
        XCTAssertNil(f.dose)
        XCTAssertNil(f.ratio)
    }
    func testZeroWeight() {
        let f = BrewFacts(doseGrams: 18, weight: 0, peakBar: nil)
        XCTAssertEqual(f.dose, 18)
        XCTAssertNil(f.ratio)
    }
    func testPeakPassthrough() {
        XCTAssertEqual(BrewFacts(doseGrams: 18, weight: 36, peakBar: 8.7).peakBar, 8.7)
        XCTAssertNil(BrewFacts(doseGrams: 18, weight: 36, peakBar: nil).peakBar)
    }
    func testMetricsInit() {
        var m = ShotMetrics()
        m.finalWeight = 40
        m.peakPressure = 9.2
        let f = BrewFacts(doseGrams: 20, metrics: m)
        XCTAssertEqual(f.ratio, 2.0)
        XCTAssertEqual(f.peakBar, 9.2)
    }
    func testLiveSequence() {
        let r = [18.0, 24, 36].map { BrewFacts(doseGrams: 18, weight: $0, peakBar: nil).ratio! }
        XCTAssertEqual(r[0], 1.0, accuracy: 1e-9)
        XCTAssertEqual(r[1], 4.0 / 3.0, accuracy: 1e-9)
        XCTAssertEqual(r[2], 2.0, accuracy: 1e-9)
    }
}
