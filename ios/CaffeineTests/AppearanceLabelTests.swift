import XCTest
@testable import Caffeine

final class AppearanceLabelTests: XCTestCase {
    func testSystemIsLabelledAuto() {
        XCTAssertEqual(Appearance(rawValue: "system")?.title, "Auto")
        XCTAssertEqual(Appearance(rawValue: "light")?.title, "Light")
        XCTAssertEqual(Appearance(rawValue: "dark")?.title, "Dark")
    }

    func testStoredRawValuesStillDecode() {
        XCTAssertEqual(Appearance(rawValue: "system"), .system)
        XCTAssertEqual(Appearance(rawValue: "light"), .light)
        XCTAssertEqual(Appearance(rawValue: "dark"), .dark)
        XCTAssertEqual(Appearance.system.rawValue, "system")
    }
}
