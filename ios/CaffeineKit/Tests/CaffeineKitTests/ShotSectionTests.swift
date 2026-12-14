import XCTest
@testable import CaffeineKit

final class ShotSectionTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Chicago")!
        c.firstWeekday = 1   // Sunday
        return c
    }()

    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    func testTodayAndYesterday() {
        let now = at(2026, 12, 13, 9)              // Sunday
        XCTAssertEqual(shotSection(for: at(2026, 12, 13, 1), now: now, calendar: cal), .today)
        XCTAssertEqual(shotSection(for: at(2026, 12, 13, 23), now: now, calendar: cal), .today)
        XCTAssertEqual(shotSection(for: at(2026, 12, 12, 23), now: now, calendar: cal), .yesterday)
    }

    func testThisWeekBeatsThisMonth() {
        let now = at(2026, 12, 16)                  // Wednesday; week starts Sun Dec 13
        XCTAssertEqual(shotSection(for: at(2026, 12, 14), now: now, calendar: cal), .thisWeek)   // Mon, not today/yesterday
        XCTAssertEqual(shotSection(for: at(2026, 12, 2), now: now, calendar: cal), .thisMonth)   // earlier in Dec, prior week
    }

    func testOlderGroupsByMonth() {
        let now = at(2026, 12, 16)
        XCTAssertEqual(shotSection(for: at(2026, 11, 30), now: now, calendar: cal), .older(year: 2026, month: 11))
        XCTAssertEqual(shotSection(for: at(2026, 11, 1), now: now, calendar: cal), .older(year: 2026, month: 11))
        XCTAssertEqual(shotSection(for: at(2025, 12, 20), now: now, calendar: cal), .older(year: 2025, month: 12))
    }

    func testYesterdayAcrossMonthBoundary() {
        let now = at(2026, 12, 1, 8)
        XCTAssertEqual(shotSection(for: at(2026, 11, 30, 20), now: now, calendar: cal), .yesterday)
    }
}
