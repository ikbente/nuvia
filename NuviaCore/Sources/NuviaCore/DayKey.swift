import Foundation

/// A calendar day as `yyyymmdd`, fixed when an entry is logged.
///
/// Storing the day instead of deriving it from a timestamp keeps a dinner on the day it
/// was eaten even after the phone changes time zone.
public struct DayKey: RawRepresentable, Codable, Hashable, Comparable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) { self.rawValue = rawValue }

    public init(_ date: Date, calendar: Calendar = .current) {
        let parts = Self.gregorian(like: calendar).dateComponents([.year, .month, .day], from: date)
        rawValue = (parts.year ?? 0) * 10_000 + (parts.month ?? 1) * 100 + (parts.day ?? 1)
    }

    public static func today(calendar: Calendar = .current) -> DayKey {
        DayKey(Date(), calendar: calendar)
    }

    /// Noon on this day, which exists in every time zone regardless of DST changes.
    public func noon(calendar: Calendar = .current) -> Date {
        let parts = DateComponents(
            year: rawValue / 10_000, month: rawValue / 100 % 100, day: rawValue % 100, hour: 12)
        return Self.gregorian(like: calendar).date(from: parts) ?? .distantPast
    }

    public func adding(days: Int, calendar: Calendar = .current) -> DayKey {
        let date = Self.gregorian(like: calendar)
            .date(byAdding: .day, value: days, to: noon(calendar: calendar))
        return date.map { DayKey($0, calendar: calendar) } ?? self
    }

    /// False for days that have not started yet. Nothing can be recorded for them.
    public func isLoggable(today: DayKey = .today()) -> Bool { self <= today }

    /// Whole days from this day to another; negative when `other` is earlier.
    public func days(until other: DayKey) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "GMT") ?? .current
        return calendar.dateComponents(
            [.day], from: noon(calendar: calendar), to: other.noon(calendar: calendar)
        ).day ?? 0
    }

    /// This day combined with the clock time of `time`.
    public func date(withTimeOf time: Date, calendar: Calendar = .current) -> Date {
        let calendar = Self.gregorian(like: calendar)
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(
            bySettingHour: clock.hour ?? 12, minute: clock.minute ?? 0, second: 0,
            of: noon(calendar: calendar)
        ) ?? noon(calendar: calendar)
    }

    /// Consecutive days from `start` through `end`.
    public static func range(from start: DayKey, through end: DayKey) -> [DayKey] {
        guard start <= end else { return [] }
        return (0...start.days(until: end)).map { start.adding(days: $0) }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Keys are always Gregorian, even if the phone displays another calendar.
    private static func gregorian(like calendar: Calendar) -> Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = calendar.timeZone
        return result
    }
}
