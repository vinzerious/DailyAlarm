import DailyAlarmCore
import Foundation
import SwiftData

extension Sequence<AlarmRecord> {
    /// Turns off One-time Alarms that have rung, then returns every Alarm ready for planning.
    func retiringSpentOneTimes() -> [DailyAlarmCore.Alarm] {
        let records = Array(self)
        records.filter(\.isSpentOneTime).forEach { $0.isEnabled = false }
        return records.map(\.core)
    }
}

/// Persisted Alarm. Maps to the core `Alarm` used for planning.
@Model
final class AlarmRecord {
    @Attribute(.unique) var id: UUID
    var hour: Int
    var minute: Int
    var repeatDayValues: [Int]
    var label: String?
    var calendarIDValue: String
    var isEnabled: Bool
    var createdAt: Date
    /// Override dates as `yyyy-MM-dd`.
    var overrideDates: [String] = []
    /// Day Off dates as `yyyy-MM-dd`.
    var dayOffDates: [String] = []
    /// One-time Alarm's pinned date as `yyyy-MM-dd`.
    var oneTimeDateValue: String?
    var weekdayTimesData: Data?
    var rotationData: Data?

    var rotation: ShiftRotation? {
        get {
            guard let rotationData, let value = try? JSONDecoder().decode(ShiftRotation.self, from: rotationData),
                  value.isValid else { return nil }
            return value
        }
        set { rotationData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    init(hour: Int = 7, minute: Int = 0, repeatDays: Set<Weekday> = Weekday.workdays) {
        self.id = UUID()
        self.hour = hour
        self.minute = minute
        self.repeatDayValues = repeatDays.map(\.rawValue).sorted()
        self.label = nil
        self.calendarIDValue = HolidayCalendarID.thaiGovernment.rawValue
        self.isEnabled = true
        self.createdAt = .now
    }

    var repeatDays: Set<Weekday> {
        get { Set(repeatDayValues.compactMap(Weekday.init(rawValue:))) }
        set { repeatDayValues = newValue.map(\.rawValue).sorted() }
    }

    var calendarID: HolidayCalendarID {
        get { HolidayCalendarID(rawValue: calendarIDValue) ?? .thaiGovernment }
        set { calendarIDValue = newValue.rawValue }
    }

    var overrides: Set<LocalDate> {
        get { Set(overrideDates.compactMap(LocalDate.init(iso:))) }
        set { overrideDates = newValue.sorted().map(\.description) }
    }

    var daysOff: Set<LocalDate> {
        get { Set(dayOffDates.compactMap(LocalDate.init(iso:))) }
        set { dayOffDates = newValue.sorted().map(\.description) }
    }

    var weekdayTimes: [Weekday: AlarmTime] {
        get {
            guard let weekdayTimesData else { return [:] }
            return (try? JSONDecoder().decode([Weekday: AlarmTime].self, from: weekdayTimesData)) ?? [:]
        }
        set {
            let main = AlarmTime(hour: hour, minute: minute)
            let exceptions = newValue.filter { day, time in
                repeatDays.contains(day) && time.isValid && time != main
            }
            weekdayTimesData = exceptions.isEmpty ? nil : try? JSONEncoder().encode(exceptions)
        }
    }

    var core: DailyAlarmCore.Alarm {
        DailyAlarmCore.Alarm(
            id: id, hour: hour, minute: minute, repeatDays: repeatDays,
            label: label?.isEmpty == true ? nil : label,
            calendarID: calendarID, isEnabled: isEnabled,
            overrides: overrides, daysOff: daysOff,
            oneTimeDate: oneTimeDateValue.flatMap(LocalDate.init(iso:)),
            weekdayTimes: weekdayTimes, rotation: rotation
        )
    }

    /// Pins a One-time Alarm to the next time it comes round; call on save and when re-enabled.
    func pinOneTime() {
        oneTimeDateValue = core.pinningOneTime(now: .now, calendar: .current).oneTimeDate?.description
    }

    /// An enabled One-time Alarm whose moment has passed: it has rung and should turn itself off.
    var isSpentOneTime: Bool {
        let alarm = core
        guard alarm.isOneTime, isEnabled else { return false }
        guard let pinned = alarm.oneTimeDate,
              let day = pinned.startOfDay(in: .current),
              let ringsAt = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day)
        else { return true }
        return ringsAt <= .now
    }
}
