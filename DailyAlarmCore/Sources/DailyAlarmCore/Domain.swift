import Foundation

/// A calendar date with no time or time zone.
public struct LocalDate: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(_ year: Int, _ month: Int, _ day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, in calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    public static func < (a: LocalDate, b: LocalDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}

/// Weekday numbered like `Calendar.Component.weekday` (Sunday = 1).
public enum Weekday: Int, CaseIterable, Codable, Sendable, Comparable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    public static let workdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]

    public static func < (a: Weekday, b: Weekday) -> Bool { a.rawValue < b.rawValue }
}

public enum HolidayCalendarID: String, CaseIterable, Codable, Sendable {
    case thaiGovernment, bot, oic
}

public struct Holiday: Hashable, Codable, Sendable {
    public let date: LocalDate
    public let nameTH: String
    public let nameEN: String

    public init(date: LocalDate, nameTH: String, nameEN: String) {
        self.date = date
        self.nameTH = nameTH
        self.nameEN = nameEN
    }
}

/// One published year of a Holiday Calendar.
public struct HolidayYear: Hashable, Codable, Sendable {
    public let year: Int
    public let source: URL
    public let holidays: [Holiday]

    public init(year: Int, source: URL, holidays: [Holiday]) {
        self.year = year
        self.source = source
        self.holidays = holidays
    }
}

public struct HolidayCalendar: Hashable, Codable, Sendable {
    public let id: HolidayCalendarID
    public let years: [HolidayYear]

    public init(id: HolidayCalendarID, years: [HolidayYear]) {
        self.id = id
        self.years = years
    }

    public func holiday(on date: LocalDate) -> Holiday? {
        years.first { $0.year == date.year }?.holidays.first { $0.date == date }
    }
}

public struct Alarm: Hashable, Codable, Sendable, Identifiable {
    public var id: UUID
    public var hour: Int
    public var minute: Int
    public var repeatDays: Set<Weekday>
    public var label: String?
    public var calendarID: HolidayCalendarID
    public var isEnabled: Bool
    /// Holidays on which this Alarm rings anyway.
    public var overrides: Set<LocalDate>
    /// Dates on which this Alarm stays silent.
    public var daysOff: Set<LocalDate>

    public init(
        id: UUID, hour: Int, minute: Int, repeatDays: Set<Weekday>, label: String?,
        calendarID: HolidayCalendarID, isEnabled: Bool,
        overrides: Set<LocalDate> = [], daysOff: Set<LocalDate> = []
    ) {
        self.id = id
        self.hour = hour
        self.minute = minute
        self.repeatDays = repeatDays
        self.label = label
        self.calendarID = calendarID
        self.isEnabled = isEnabled
        self.overrides = overrides
        self.daysOff = daysOff
    }
}

/// One Occurrence of an Alarm and whether it rings.
public struct PlannedRing: Hashable, Sendable {
    public enum Decision: Hashable, Sendable {
        case ring
        case ringOverride(Holiday)
        case skipHoliday(Holiday)
        case skipDayOff

        public var rings: Bool {
            switch self {
            case .ring, .ringOverride: true
            case .skipHoliday, .skipDayOff: false
            }
        }
    }

    public let alarmID: UUID
    public let localDate: LocalDate
    public let date: Date
    public let decision: Decision
}
