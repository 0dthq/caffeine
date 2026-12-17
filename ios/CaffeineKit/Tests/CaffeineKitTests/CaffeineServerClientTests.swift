import XCTest
@testable import CaffeineKit

/// Exercises CaffeineServerClient against the shared StubURLProtocol (defined in
/// ProfileTests) so we check the exact method, path, body, and decoding the
/// phone will use against the real server — without a live box.
final class CaffeineServerClientTests: XCTestCase {

    private func client() -> CaffeineServerClient {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [StubURLProtocol.self]
        StubURLProtocol.seen = []
        return CaffeineServerClient(baseURL: URL(string: "http://192.168.1.50")!,
                                    session: URLSession(configuration: cfg))
    }

    /// URLProtocol delivers the body on the stream, not httpBody; read whichever is set.
    private func bodyOf(_ req: URLRequest) -> Data {
        if let b = req.httpBody { return b }
        guard let s = req.httpBodyStream else { return Data() }
        s.open(); defer { s.close() }
        var d = Data(); var buf = [UInt8](repeating: 0, count: 4096)
        while s.hasBytesAvailable { let n = s.read(&buf, maxLength: 4096); if n <= 0 { break }; d.append(buf, count: n) }
        return d
    }

    func testListHitsTheSchedulesPathAndDecodes() async throws {
        StubURLProtocol.handler = { _ in
            (200, Data(#"[{"id":"a","name":"Weekday","enabled":true,"time_of_day":"07:00","weekday_mask":62}]"#.utf8))
        }
        let items = try await client().schedules()
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].id, "a")
        XCTAssertEqual(items[0].weekdayMask, 62)
        XCTAssertEqual(StubURLProtocol.seen, ["GET /api/v1/preheat/schedules"])
    }

    func testCreatePostsSnakeCaseBodyToSchedules() async throws {
        var sent = Data()
        StubURLProtocol.handler = { req in
            sent = self.bodyOf(req)
            return (201, Data(#"{"id":"srv-1","name":"Weekday","enabled":true,"time_of_day":"07:00","weekday_mask":62}"#.utf8))
        }
        let created = try await client().create(ServerPreheatSchedule(
            local: PreheatSchedule(name: "Weekday", weekdays: [2, 3, 4, 5, 6], hour: 7, minute: 0)))
        XCTAssertEqual(created.id, "srv-1")
        XCTAssertEqual(StubURLProtocol.seen, ["POST /api/v1/preheat/schedules"])
        let obj = try JSONSerialization.jsonObject(with: sent) as! [String: Any]
        XCTAssertEqual(obj["time_of_day"] as? String, "07:00")
        XCTAssertEqual(obj["weekday_mask"] as? Int, 62)
    }

    func testUpdatePutsToTheIdPath() async throws {
        StubURLProtocol.handler = { _ in
            (200, Data(#"{"id":"srv-1","name":"off","enabled":false,"time_of_day":"08:00","weekday_mask":1}"#.utf8))
        }
        let updated = try await client().update(id: "srv-1",
            ServerPreheatSchedule(name: "off", enabled: false, timeOfDay: "08:00", weekdayMask: 1))
        XCTAssertFalse(updated.enabled)
        XCTAssertEqual(StubURLProtocol.seen, ["PUT /api/v1/preheat/schedules/srv-1"])
    }

    func testDeleteSendsDeleteAndAcceptsNoContent() async throws {
        StubURLProtocol.handler = { _ in (204, Data()) }
        try await client().delete(id: "srv-1")
        XCTAssertEqual(StubURLProtocol.seen, ["DELETE /api/v1/preheat/schedules/srv-1"])
    }

    func testStatusDecodesTimesAndTimezone() async throws {
        StubURLProtocol.handler = { _ in
            (200, Data(#"{"next_scheduled":"2026-12-17T07:00:00Z","next_schedule":"Weekday","timezone":"America/Chicago"}"#.utf8))
        }
        let s = try await client().status()
        XCTAssertEqual(s.timezone, "America/Chicago")
        XCTAssertEqual(s.nextSchedule, "Weekday")
        XCTAssertNotNil(s.nextScheduled)
        XCTAssertNil(s.lastTriggered)  // omitted zero value -> nil
        XCTAssertEqual(StubURLProtocol.seen, ["GET /api/v1/preheat/status"])
    }

    func testBadStatusSurfacesTheCode() async throws {
        StubURLProtocol.handler = { _ in (502, Data(#"{"error":"machine unreachable"}"#.utf8)) }
        do {
            _ = try await client().triggerNow()
            XCTFail("expected failure")
        } catch let CaffeineServerClient.Failure.badStatus(code, _) {
            XCTAssertEqual(code, 502)
        }
    }
}
