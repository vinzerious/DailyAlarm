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
            let weekday = Weekday(rawValue: calendar.component(.weekday, from: day))
            let time = alarm.time(on: weekday)
            guard
                occurs(alarm, on: day, weekday: weekday, calendar: calendar),
                let date = calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: day),
                date > now, date < end
            else { continue }
            let localDate = LocalDate(day, in: calendar)
            let decision = decide(alarm, on: localDate, holidays: holidays)
            rings.append(PlannedRing(alarmID: alarm.id, localDate: localDate, date: date, decision: decision))
        }
    }
    return rings.sorted { $0.date < $1.date }
}

/// The next occurrence that will actually ring, including any Holiday Override.
public func nextRingingOccurrence(
    for alarm: Alarm, calendars: [HolidayCalendar], now: Date, calendar: Calendar
) -> PlannedRing? {
    planRings(alarms: [alarm], calendars: calendars, now: now, calendar: calendar)
        .first { $0.decision.rings }
}

private func occurs(_ alarm: Alarm, on day: Date, weekday: Weekday?, calendar: Calendar) -> Bool {
    if alarm.isOneTime {
        return alarm.oneTimeDate == LocalDate(day, in: calendar)
    }
    guard let weekday else { return false }
    return alarm.repeatDays.contains(weekday)
}

/// Precedence: Day Off → skip; One-time → ring; Uncovered Date → ring;
/// Holiday with Override → ring; Holiday → skip; else ring.
private func decide(_ alarm: Alarm, on date: LocalDate, holidays: HolidayCalendar?) -> PlannedRing.Decision {
    if alarm.daysOff.contains(date) { return .skipDayOff }
    if alarm.isOneTime { return .ring }
    guard let holidays, holidays.covers(year: date.year) else { return .ringUncovered }
    guard let holiday = holidays.holiday(on: date) else { return .ring }
    return alarm.overrides.contains(date) ? .ringOverride(holiday) : .skipHoliday(holiday)
}
