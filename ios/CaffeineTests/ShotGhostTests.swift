import XCTest
import SwiftData
import CaffeineKit
@testable import Caffeine

@MainActor
final class ShotGhostTests: XCTestCase {
    private var container: ModelContainer!

    override func setUpWithError() throws {
        container = try ModelContainer(for: ShotRecord.self, BeanBag.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    private func shot(_ profile: String, at t: TimeInterval, rating: Int? = nil) -> ShotRecord {
        let s = ShotRecord(startedAt: Date(timeIntervalSince1970: t), source: .bookoo, name: "s", profileName: profile, samples: [])
        s.rating = rating
        container.mainContext.insert(s)
        return s
    }

    func testHighestRatingWins() {
        let a = shot("P", at: 100, rating: 3), b = shot("P", at: 200, rating: 5), c = shot("P", at: 300, rating: 4)
        XCTAssertTrue(ghostShot(for: "P", in: [a, b, c], excluding: nil) === b)
        XCTAssertEqual(ghostKind(for: "P", in: [a, b, c], excluding: nil), .best)
    }

    func testRatingTieBrokenByMostRecent() {
        let a = shot("P", at: 100, rating: 5), b = shot("P", at: 300, rating: 5), c = shot("P", at: 200, rating: 2)
        XCTAssertTrue(ghostShot(for: "P", in: [a, b, c], excluding: nil) === b)
    }

    func testNoneRatedReturnsMostRecentAsLast() {
        let a = shot("P", at: 100), b = shot("P", at: 300), c = shot("P", at: 200)
        XCTAssertTrue(ghostShot(for: "P", in: [a, b, c], excluding: nil) === b)
        XCTAssertEqual(ghostKind(for: "P", in: [a, b, c], excluding: nil), .last)
    }

    func testRatedBeatsMoreRecentUnrated() {
        let a = shot("P", at: 100, rating: 1), b = shot("P", at: 900)
        XCTAssertTrue(ghostShot(for: "P", in: [a, b], excluding: nil) === a)
    }

    func testNoMatchingProfileIsNil() {
        let a = shot("Other", at: 100, rating: 5)
        XCTAssertNil(ghostShot(for: "P", in: [a], excluding: nil))
        XCTAssertNil(ghostKind(for: "P", in: [a], excluding: nil))
    }

    func testExcludedShotIsNeverReturned() {
        let a = shot("P", at: 100, rating: 3), live = shot("P", at: 500, rating: 5)
        XCTAssertTrue(ghostShot(for: "P", in: [a, live], excluding: live) === a)
        XCTAssertNil(ghostShot(for: "P", in: [live], excluding: live))
    }
}
