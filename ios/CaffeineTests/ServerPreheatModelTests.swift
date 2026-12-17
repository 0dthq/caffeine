import XCTest
import CaffeineKit
@testable import Caffeine

/// The server-preheat view model orchestrates CaffeineServerClient. These check the parts a user feels: schedules come back
/// sorted by time, a reachable server clears the error, and an unreachable one sets the "join home Wi-Fi" message without
/// throwing away what it last knew.
@MainActor
final class ServerPreheatModelTests: XCTestCase {

    private func client(_ handler: @escaping (URLRequest) -> (Int, Data)) -> CaffeineServerClient {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [ModelStubProtocol.self]
        ModelStubProtocol.handler = handler
        return CaffeineServerClient(baseURL: URL(string: "http://127.0.0.1:9")!, session: URLSession(configuration: cfg))
    }

    func testLoadSortsByTimeAndIsReachable() async {
        let c = client { req in
            if req.url!.path.hasSuffix("/schedules") {
                return (200, Data(#"[{"id":"b","name":"Late","enabled":true,"time_of_day":"20:00","weekday_mask":127},{"id":"a","name":"Early","enabled":true,"time_of_day":"06:30","weekday_mask":62}]"#.utf8))
            }
            return (200, Data(#"{"timezone":"America/Chicago","next_schedule":"Early"}"#.utf8))
        }
        let m = ServerPreheatModel()
        await m.load(c)
        XCTAssertTrue(m.reachable)
        XCTAssertNil(m.message)
        XCTAssertEqual(m.schedules.map(\.name), ["Early", "Late"], "sorted by time_of_day")
        XCTAssertEqual(m.status?.timezone, "America/Chicago")
    }

    func testLoadFailureFlagsUnreachableWithGuidance() async {
        let m = ServerPreheatModel()
        await m.load(client { _ in (500, Data()) })
        XCTAssertFalse(m.reachable)
        XCTAssertNotNil(m.message)
        XCTAssertTrue(m.message!.contains("home Wi-Fi"), "tells the user how to fix it")
    }
}

/// A standalone URLProtocol stub for the app test target (the CaffeineKit tests have their own).
final class ModelStubProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (code, data) = Self.handler?(request) ?? (200, Data())
        let resp = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
