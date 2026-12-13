import XCTest
@testable import CaffeineKit

final class SampleDownsampleTests: XCTestCase {
    private func make(_ n: Int) -> [ShotSample] {
        (0..<n).map { ShotSample(t: Double($0) * 0.1, w: Double($0)) }
    }

    func testLargeInputIsReducedKeepingEndsAndOrder() {
        let input = make(1000)
        let out = downsample(input, limit: 50)
        XCTAssertLessThanOrEqual(out.count, 50)
        XCTAssertGreaterThan(out.count, 2)
        XCTAssertEqual(out.first, input.first)
        XCTAssertEqual(out.last, input.last)
        for i in 1..<out.count { XCTAssertGreaterThan(out[i].t, out[i - 1].t) }
    }

    func testEmptyInputReturnsEmpty() {
        XCTAssertEqual(downsample([], limit: 50), [])
    }

    func testSmallInputUnchanged() {
        let input = make(30)
        XCTAssertEqual(downsample(input, limit: 50), input)
        XCTAssertEqual(downsample(input, limit: 30), input)
    }

    func testNonPositiveMaxIsSafe() {
        let input = make(10)
        XCTAssertEqual(downsample(input, limit: 0), [])
        XCTAssertEqual(downsample(input, limit: -3), [])
        XCTAssertEqual(downsample(input, limit: 1), [input[0]])
    }

    func testMaxTwoKeepsEnds() {
        let input = make(100)
        XCTAssertEqual(downsample(input, limit: 2), [input[0], input[99]])
    }
}
