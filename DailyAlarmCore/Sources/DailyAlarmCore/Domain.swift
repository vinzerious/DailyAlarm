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

    /// Holiday data is Gregorian. A device calendar may not be (Thai regions default to Buddhist,
    /// where 2026 reads as 2569), so only its time zone is used.
    private static func gregorian(like calendar: Calendar) -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }

    public init(_ date: Date, in calendar: Calendar) {
        let c = Self.gregorian(like: calendar).dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    /// Midnight at the start of this date in `calendar`'s time zone.
    public func startOfDay(in calendar: Calendar) -> Date? {
        Self.gregorian(like: calendar).date(from: DateComponents(year: year, month: month, day: day))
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

    /// Whether this calendar has published data for `year`; dates in other years are Uncovered Dates.
    public func covers(year: Int) -> Bool {
        years.contains { $0.year == year }
    }

    public func holiday(on date: LocalDate) -> Holiday? {
        years.first { $0.year == date.year }?.holidays.first { $0.date == date }
    }
}

public struct AlarmTime: Hashable, Codable, Sendable {
    public let hour: Int
    public let minute: Int

    public init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    public var isValid: Bool {
        (0..<24).contains(hour) && (0..<60).contains(minute)
    }
}

public struct ShiftRotation: Hashable, Codable, Sendable {
    public let daysOn: Int
    public let daysOff: Int
    public let firstDay: LocalDate

    public init(daysOn: Int, daysOff: Int, firstDay: LocalDate) {
        self.daysOn = daysOn
        self.daysOff = daysOff
        self.firstDay = firstDay
    }

    public var isValid: Bool {
        (1...14).contains(daysOn) && (1...14).contains(daysOff)
    }

    public func includes(_ date: LocalDate) -> Bool {
        guard isValid, date >= firstDay else { return false }
        // Compare civil days independently of daylight-saving changes.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let start = firstDay.startOfDay(in: calendar), let end = date.startOfDay(in: calendar),
              let elapsed = calendar.dateComponents([.day], from: start, to: end).day else { return false }
        return elapsed % (daysOn + daysOff) < daysOn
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
    /// For a One-time Alarm (no Repeat Days): the date it rings on, pinned when saved.
    public var oneTimeDate: LocalDate?

    public var weekdayTimes: [Weekday: AlarmTime]?
    public var rotation: ShiftRotation?

    public var mainTime: AlarmTime { AlarmTime(hour: hour, minute: minute) }

    public var weekdayExceptions: [Weekday: AlarmTime] {
        guard rotation == nil else { return [:] }
        return (weekdayTimes ?? [:]).filter { day, time in
            repeatDays.contains(day) && time.isValid && time != mainTime
        }
    }

    public func time(on weekday: Weekday?) -> AlarmTime {
        if rotation == nil, let weekday, repeatDays.contains(weekday), let time = weekdayTimes?[weekday], time.isValid {
            return time
        }
        return mainTime
    }

    public var isOneTime: Bool { rotation == nil && repeatDays.isEmpty }

    /// A copy with `oneTimeDate` pinned to the next date this Alarm's time comes round
    /// (today if still ahead of `now`, else tomorrow); cleared for repeating Alarms.
    public func pinningOneTime(now: Date, calendar: Calendar) -> Alarm {
        var copy = self
        guard isOneTime else {
            copy.oneTimeDate = nil
            return copy
        }
        let today = calendar.startOfDay(for: now)
        let todayAtTime = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: today)!
        let day = todayAtTime > now ? today : calendar.date(byAdding: .day, value: 1, to: today)!
        copy.oneTimeDate = LocalDate(day, in: calendar)
        return copy
    }

    public init(
        id: UUID, hour: Int, minute: Int, repeatDays: Set<Weekday>, label: String?,
        calendarID: HolidayCalendarID, isEnabled: Bool,
        overrides: Set<LocalDate> = [], daysOff: Set<LocalDate> = [], oneTimeDate: LocalDate? = nil,
        weekdayTimes: [Weekday: AlarmTime]? = nil, rotation: ShiftRotation? = nil
    ) {
        self.weekdayTimes = weekdayTimes
        self.rotation = rotation
        self.oneTimeDate = oneTimeDate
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
        /// Rings because the Holiday Calendar has no data for this date's year.
        case ringUncovered
        case skipHoliday(Holiday)
        case skipDayOff

        public var rings: Bool {
            switch self {
            case .ring, .ringOverride, .ringUncovered: true
            case .skipHoliday, .skipDayOff: false
            }
        }
    }

    public let alarmID: UUID
    public let localDate: LocalDate
    public let date: Date
    public let decision: Decision
}
