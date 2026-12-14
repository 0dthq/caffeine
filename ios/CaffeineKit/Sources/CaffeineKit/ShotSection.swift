import Foundation

/// Which dated group a shot's list row falls under. The Shots list shows one header per group, newest first, so a long history reads
/// as "Today / Yesterday / Earlier this week / Earlier this month / <Month Year>" instead of one undifferentiated scroll.
public enum ShotSection: Equatable, Sendable {
    case today
    case yesterday
    case thisWeek
    case thisMonth
    case older(year: Int, month: Int)
}

/// The group a shot belongs to, computed relative to `now` (passed in, so it is testable) in the given `calendar`.
/// Today and Yesterday are checked before the week and month, so a shot from yesterday reads as "Yesterday" even though it is also
/// in this week. Shots older than this month group by their own calendar month.
public func shotSection(for date: Date, now: Date, calendar: Calendar) -> ShotSection {
    let dayStart = calendar.startOfDay(for: date)
    let nowStart = calendar.startOfDay(for: now)
    if dayStart == nowStart { return .today }
    if let y = calendar.date(byAdding: .day, value: -1, to: nowStart), dayStart == y { return .yesterday }
    if calendar.isDate(date, equalTo: now, toGranularity: .weekOfYear) { return .thisWeek }
    if calendar.isDate(date, equalTo: now, toGranularity: .month) { return .thisMonth }
    let c = calendar.dateComponents([.year, .month], from: date)
    return .older(year: c.year ?? 0, month: c.month ?? 0)
}
