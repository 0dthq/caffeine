import Foundation

/// The caffeine server's preheat API on the home network
/// (`/api/v1/preheat/...`). The server is the always-on box that actually
/// warms the machine on schedule; the phone is just a client that edits the
/// schedules it fires. LAN-only, no auth — reachable only on the home Wi-Fi,
/// the same as the machine itself.
public struct CaffeineServerClient: Sendable {
    public var baseURL: URL
    public var session: URLSession

    public enum Failure: Error, Equatable {
        case badStatus(Int, String)
        case badResponse
    }

    public init(baseURL: URL, session: URLSession = CaffeineServerClient.makeSession()) {
        self.baseURL = baseURL
        self.session = session
    }

    public static func makeSession() -> URLSession {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }

    // MARK: schedules

    public func schedules() async throws -> [ServerPreheatSchedule] {
        try decode(try await send("GET", "preheat/schedules"))
    }

    /// Create a schedule. The server mints the id and returns the full row.
    @discardableResult
    public func create(_ schedule: ServerPreheatSchedule) async throws -> ServerPreheatSchedule {
        try decode(try await send("POST", "preheat/schedules", body: try encode(schedule)))
    }

    /// Update an existing schedule. The id comes from the path; the server
    /// ignores any id in the body.
    @discardableResult
    public func update(id: String, _ schedule: ServerPreheatSchedule) async throws -> ServerPreheatSchedule {
        try decode(try await send("PUT", "preheat/schedules/\(Self.escape(id))", body: try encode(schedule)))
    }

    public func delete(id: String) async throws {
        _ = try await send("DELETE", "preheat/schedules/\(Self.escape(id))")
    }

    // MARK: status / manual trigger

    public func status() async throws -> PreheatStatus {
        try decodeStatus(try await send("GET", "preheat/status"))
    }

    /// Fire preheat right now. Returns the refreshed status (the server returns
    /// 502 if the machine itself is unreachable).
    @discardableResult
    public func triggerNow() async throws -> PreheatStatus {
        try decodeStatus(try await send("POST", "preheat/now"))
    }

    // MARK: transport

    func send(_ method: String, _ path: String, body: Data? = nil) async throws -> Data {
        var base = baseURL.absoluteString
        while base.hasSuffix("/") { base.removeLast() }
        let target = URL(string: "\(base)/api/v1/\(path)") ?? baseURL.appendingPathComponent("api/v1/\(path)")
        var req = URLRequest(url: target)
        req.httpMethod = method
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw Failure.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw Failure.badStatus(http.statusCode, String(decoding: data.prefix(300), as: UTF8.self))
        }
        return data
    }

    func encode<T: Encodable>(_ value: T) throws -> Data {
        try JSONEncoder().encode(value)
    }

    func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw Failure.badResponse }
    }

    func decodeStatus(_ data: Data) throws -> PreheatStatus {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        do { return try dec.decode(PreheatStatus.self, from: data) } catch { throw Failure.badResponse }
    }

    static func escape(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "/"))) ?? s
    }
}

/// The server's live preheat state: the last trigger and the next scheduled
/// one. The zero-value times are omitted by the server, so they decode as nil.
public struct PreheatStatus: Codable, Equatable, Sendable {
    public var lastTriggered: Date?
    public var lastSource: String?
    public var lastError: String?
    public var nextScheduled: Date?
    public var nextSchedule: String?
    /// The zone the stored HH:MM times are read in (the server's local zone).
    public var timezone: String

    public init(lastTriggered: Date? = nil, lastSource: String? = nil, lastError: String? = nil,
                nextScheduled: Date? = nil, nextSchedule: String? = nil, timezone: String = "") {
        self.lastTriggered = lastTriggered
        self.lastSource = lastSource
        self.lastError = lastError
        self.nextScheduled = nextScheduled
        self.nextSchedule = nextSchedule
        self.timezone = timezone
    }

    enum CodingKeys: String, CodingKey {
        case lastTriggered = "last_triggered"
        case lastSource = "last_source"
        case lastError = "last_error"
        case nextScheduled = "next_scheduled"
        case nextSchedule = "next_schedule"
        case timezone
    }
}
