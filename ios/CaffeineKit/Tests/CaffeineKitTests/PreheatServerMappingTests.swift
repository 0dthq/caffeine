import XCTest
@testable import CaffeineKit

/// The pure, risk-bearing logic for Approach A: mapping the phone's
/// PreheatSchedule (weekday 1=Sun…7=Sat, hour+minute) to and from the caffeine
/// server's wire shape (weekday_mask Sun=bit0…Sat=bit6, time_of_day "HH:MM").
/// If this mapping is wrong the machine preheats on the wrong day or hour.
final class PreheatServerMappingTests: XCTestCase {

    // MARK: weekday mask <-> weekday set

    func testWeekdayMaskMatchesTheServerBitLayout() {
        // Mon–Fri: iOS {2,3,4,5,6} -> bits 1,2,3,4,5 = 0b0111110 = 62 (the server's own example).
        XCTAssertEqual(ServerPreheatSchedule.mask(fromWeekdays: [2, 3, 4, 5, 6]), 62)
        // Every day -> all 7 bits.
        XCTAssertEqual(ServerPreheatSchedule.mask(fromWeekdays: [1, 2, 3, 4, 5, 6, 7]), 0b1111111)
        // Sunday only -> bit0.
        XCTAssertEqual(ServerPreheatSchedule.mask(fromWeekdays: [1]), 1)
        // Saturday only -> bit6.
        XCTAssertEqual(ServerPreheatSchedule.mask(fromWeekdays: [7]), 64)
        // Out-of-range weekdays are dropped, not shifted into the wrong bit.
        XCTAssertEqual(ServerPreheatSchedule.mask(fromWeekdays: [0, 2, 8]), 1 << 1)
    }

    func testWeekdaysFromMaskInverts() {
        XCTAssertEqual(ServerPreheatSchedule.weekdays(fromMask: 62), [2, 3, 4, 5, 6])
        XCTAssertEqual(ServerPreheatSchedule.weekdays(fromMask: 0b1111111), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(ServerPreheatSchedule.weekdays(fromMask: 1), [1])
        XCTAssertEqual(ServerPreheatSchedule.weekdays(fromMask: 64), [7])
        // Round-trip for every mask the server accepts (1..127).
        for mask in 1...127 {
            XCTAssertEqual(ServerPreheatSchedule.mask(fromWeekdays: ServerPreheatSchedule.weekdays(fromMask: mask)), mask)
        }
    }

    // MARK: time of day

    func testTimeOfDayIsZeroPaddedHHMM() {
        XCTAssertEqual(ServerPreheatSchedule.timeOfDay(hour: 7, minute: 0), "07:00")
        XCTAssertEqual(ServerPreheatSchedule.timeOfDay(hour: 14, minute: 30), "14:30")
        XCTAssertEqual(ServerPreheatSchedule.timeOfDay(hour: 0, minute: 5), "00:05")
        // Out-of-range is clamped into a valid HH:MM (the server rejects anything else).
        XCTAssertEqual(ServerPreheatSchedule.timeOfDay(hour: 30, minute: -5), "23:00")
    }

    func testHourMinuteParseBackFromTimeOfDay() {
        let s = ServerPreheatSchedule(id: "x", name: "", enabled: true, timeOfDay: "06:45", weekdayMask: 2)
        XCTAssertEqual(s.hour, 6)
        XCTAssertEqual(s.minute, 45)
    }

    // MARK: bridges to/from the local model

    func testFromLocalBuildsAServerPayload() {
        let local = PreheatSchedule(name: "Weekday", weekdays: [2, 3, 4, 5, 6], hour: 7, minute: 0, enabled: true)
        let server = ServerPreheatSchedule(local: local)
        XCTAssertEqual(server.name, "Weekday")
        XCTAssertTrue(server.enabled)
        XCTAssertEqual(server.timeOfDay, "07:00")
        XCTAssertEqual(server.weekdayMask, 62)
        // The phone never sets the id; the server mints one on create.
        XCTAssertEqual(server.id, "")
    }

    func testAsLocalReusesTheDisplayHelpers() {
        let server = ServerPreheatSchedule(id: "3f2504e0-4f89-41d3-9a0c-0305e82c3301",
                                           name: "", enabled: true, timeOfDay: "07:00", weekdayMask: 62)
        let local = server.asLocal
        XCTAssertEqual(local.weekdays, [2, 3, 4, 5, 6])
        XCTAssertEqual(local.hour, 7)
        XCTAssertEqual(local.daysText, "Mon–Fri")
        XCTAssertEqual(local.displayName, "Preheat")  // empty name falls back
        // A UUID-string server id round-trips into the local UUID id.
        XCTAssertEqual(local.id.uuidString.lowercased(), "3f2504e0-4f89-41d3-9a0c-0305e82c3301")
    }

    // MARK: wire Codable

    func testDecodesServerJSONAndIgnoresTimestamps() throws {
        let json = """
        {"id":"abc","name":"Weekend","enabled":false,"time_of_day":"08:15",
         "weekday_mask":65,"created_at":"2026-12-16T00:00:00Z","updated_at":"2026-12-16T00:00:00Z"}
        """.data(using: .utf8)!
        let s = try JSONDecoder().decode(ServerPreheatSchedule.self, from: json)
        XCTAssertEqual(s.id, "abc")
        XCTAssertEqual(s.name, "Weekend")
        XCTAssertFalse(s.enabled)
        XCTAssertEqual(s.timeOfDay, "08:15")
        XCTAssertEqual(s.weekdayMask, 65)  // Sun+Sat
        XCTAssertEqual(ServerPreheatSchedule.weekdays(fromMask: s.weekdayMask), [1, 7])
    }

    func testEncodesSnakeCaseForCreate() throws {
        let s = ServerPreheatSchedule(local: PreheatSchedule(name: "n", weekdays: [1], hour: 9, minute: 5, enabled: true))
        let data = try JSONEncoder().encode(s)
        let obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertEqual(obj["time_of_day"] as? String, "09:05")
        XCTAssertEqual(obj["weekday_mask"] as? Int, 1)
        XCTAssertEqual(obj["name"] as? String, "n")
        XCTAssertNotNil(obj["enabled"])
    }
}
