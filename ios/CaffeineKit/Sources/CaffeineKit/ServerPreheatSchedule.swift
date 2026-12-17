import Foundation

/// A preheat schedule as the caffeine server stores and fires it.
///
/// This is the wire shape of `/api/v1/preheat/schedules`. Unlike
/// ``PreheatSchedule`` — which is a *local notification* the phone can only act
/// on when it is awake — a schedule the server holds is fired autonomously by
/// the always-on box: the server's scheduler ticks every minute and sends
/// `GET machine/api/v1/action/preheat` when `timeOfDay` + a `weekdayMask` day
/// match the machine's local time. The phone only has to be on the home Wi-Fi
/// to *edit* these; warming happens with the phone asleep, away, or off.
///
/// The server owns the id (a UUID string minted on create) and the timestamps,
/// so we decode but never send them.
public struct ServerPreheatSchedule: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var enabled: Bool
    /// "HH:MM", 24-hour, in the machine's local time zone.
    public var timeOfDay: String
    /// 7-bit mask, Sunday = bit0 … Saturday = bit6. 62 = Mon–Fri.
    public var weekdayMask: Int

    public init(id: String = "", name: String = "", enabled: Bool = true,
                timeOfDay: String = "07:00", weekdayMask: Int = 0b0111110) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.timeOfDay = timeOfDay
        self.weekdayMask = weekdayMask
    }

    // created_at / updated_at are intentionally absent: the server fills them,
    // and listing only the keys we care about makes extra response keys harmless.
    enum CodingKeys: String, CodingKey {
        case id, name, enabled
        case timeOfDay = "time_of_day"
        case weekdayMask = "weekday_mask"
    }
}

public extension ServerPreheatSchedule {
    /// iOS calendar weekdays (1 = Sunday … 7 = Saturday) → the server's mask
    /// (Sunday = bit0 … Saturday = bit6). Out-of-range weekdays are dropped so
    /// a bad value can never set the wrong day's bit.
    static func mask(fromWeekdays weekdays: Set<Int>) -> Int {
        weekdays.filter { (1...7).contains($0) }.reduce(0) { $0 | (1 << ($1 - 1)) }
    }

    /// The inverse of ``mask(fromWeekdays:)``.
    static func weekdays(fromMask mask: Int) -> Set<Int> {
        var out = Set<Int>()
        for wd in 1...7 where mask & (1 << (wd - 1)) != 0 { out.insert(wd) }
        return out
    }

    /// A zero-padded "HH:MM", clamped into a value the server will accept.
    static func timeOfDay(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", min(max(hour, 0), 23), min(max(minute, 0), 59))
    }

    var hour: Int { Int(timeOfDay.split(separator: ":").first ?? "0") ?? 0 }

    var minute: Int {
        let parts = timeOfDay.split(separator: ":")
        return parts.count > 1 ? Int(parts[1]) ?? 0 : 0
    }

    /// Build a create/update payload from the phone's local model. The id is
    /// left empty — the server mints it on create, and callers pass the known
    /// id explicitly to update.
    init(local: PreheatSchedule) {
        self.init(id: "", name: local.name, enabled: local.enabled,
                  timeOfDay: Self.timeOfDay(hour: local.hour, minute: local.minute),
                  weekdayMask: Self.mask(fromWeekdays: local.weekdays))
    }

    /// Present a server schedule through the local model so the UI can reuse
    /// its display helpers (`daysText`, `displayName`, `nextTrigger`). The
    /// server id is a UUID string, so it round-trips into the local UUID id;
    /// a non-UUID id falls back to a fresh UUID (display only).
    var asLocal: PreheatSchedule {
        PreheatSchedule(id: UUID(uuidString: id) ?? UUID(),
                        name: name,
                        weekdays: Self.weekdays(fromMask: weekdayMask),
                        hour: hour, minute: minute, enabled: enabled)
    }
}
