import Foundation

/// Every Occurrence of the enabled Alarms in `(now, now + windowDays days)`, sorted by date,
/// each with the decision whether it rings.
public func planRings(
    alarms: [Alarm],
    calendars: [HolidayCalendar],
    now: Date,
    calendar: Calendar,
    windowDays: Int = 30
) -> [PlannedRing] {
    let end = calendar.date(byAdding: .day, value: windowDays, to: now)!
    let startOfToday = calendar.startOfDay(for: now)

    var rings: [PlannedRing] = []
    for alarm in alarms where alarm.isEnabled {
        let holidays = calendars.first { $0.id == alarm.calendarID }
        for offset in 0...windowDays {
            let day = calendar.date(byAdding: .day, value: offset, to: startOfToday)!
            guard
                let weekday = Weekday(rawValue: calendar.component(.weekday, from: day)),
                alarm.repeatDays.contains(weekday),
                let date = calendar.date(bySettingHour: alarm.hour, minute: alarm.minute, second: 0, of: day),
                date > now, date < end
            else { continue }
            let localDate = LocalDate(day, in: calendar)
            let decision = decide(alarm, on: localDate, holidays: holidays)
            rings.append(PlannedRing(alarmID: alarm.id, localDate: localDate, date: date, decision: decision))
        }
    }
    return rings.sorted { $0.date < $1.date }
}

/// Precedence: Day Off → skip; Holiday with Override → ring; Holiday → skip; else ring.
private func decide(_ alarm: Alarm, on date: LocalDate, holidays: HolidayCalendar?) -> PlannedRing.Decision {
    if alarm.daysOff.contains(date) { return .skipDayOff }
    guard let holiday = holidays?.holiday(on: date) else { return .ring }
    return alarm.overrides.contains(date) ? .ringOverride(holiday) : .skipHoliday(holiday)
}
