import Foundation
import Testing
import DailyAlarmCore

/// Fixed Bangkok calendar so tests do not depend on the machine's time zone.
let bangkok: Calendar = {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "Asia/Bangkok")!
    return cal
}()

func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
    bangkok.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

func alarm(
    _ hour: Int = 7, _ minute: Int = 0,
    on days: Set<Weekday> = Weekday.workdays,
    calendar: HolidayCalendarID = .thaiGovernment,
    enabled: Bool = true
) -> Alarm {
    Alarm(id: UUID(), hour: hour, minute: minute, repeatDays: days, label: nil,
          calendarID: calendar, isEnabled: enabled)
}

func calendarWith(_ id: HolidayCalendarID, _ holidays: [(LocalDate, String)], years: [Int] = [2026, 2027]) -> HolidayCalendar {
    HolidayCalendar(id: id, years: years.map { year in
        HolidayYear(
            year: year,
            source: URL(string: "https://example.org/\(year)")!,
            holidays: holidays.filter { $0.0.year == year }
                .map { Holiday(date: $0.0, nameTH: $0.1, nameEN: $0.1) }
        )
    })
}

func government(_ holidays: [(LocalDate, String)], years: [Int] = [2026, 2027]) -> HolidayCalendar {
    calendarWith(.thaiGovernment, holidays, years: years)
}

@Suite("planRings")
struct PlanRingsTests {
    @Test("rings only on Repeat Days within the window")
    func repeatDaysOnly() {
        // Mon 2026-12-07 00:00, window of 7 days → Mon..Sun.
        let rings = planRings(
            alarms: [alarm(7, 0, on: [.monday, .wednesday])],
            calendars: [government([])],
            now: at(2026, 12, 7),
            calendar: bangkok,
            windowDays: 7
        )
        #expect(rings.map(\.localDate) == [LocalDate(2026, 12, 7), LocalDate(2026, 12, 9)])
        #expect(rings.map(\.date) == [at(2026, 12, 7, 7), at(2026, 12, 9, 7)])
        #expect(rings.allSatisfy { $0.decision == .ring })
    }

    @Test("Skips an Occurrence on a Holiday in the Alarm's Holiday Calendar")
    func skipsHoliday() {
        // Thu 2026-12-10 is Constitution Day.
        let constitution = Holiday(date: LocalDate(2026, 12, 10), nameTH: "วันรัฐธรรมนูญ", nameEN: "Constitution Day")
        let cal = HolidayCalendar(id: .thaiGovernment, years: [
            HolidayYear(year: 2026, source: URL(string: "https://example.org")!, holidays: [constitution]),
        ])
        let rings = planRings(
            alarms: [alarm(7, 0, on: [.wednesday, .thursday, .friday])],
            calendars: [cal],
            now: at(2026, 12, 7),
            calendar: bangkok,
            windowDays: 7
        )
        #expect(rings.map(\.decision) == [.ring, .skipHoliday(constitution), .ring])
    }

    @Test("Holiday Calendar choice matters: a Government-only Holiday Skips Government Alarms, BOT Alarms ring")
    func calendarChoice() {
        // Mon 2027-05-10: hypothetical Royal Ploughing Day, Government-only.
        let ploughing = (LocalDate(2027, 5, 10), "Royal Ploughing Day")
        let gov = alarm(7, 0, on: [.monday])
        let bot = alarm(7, 0, on: [.monday], calendar: .bot)
        let rings = planRings(
            alarms: [gov, bot],
            calendars: [government([ploughing]), calendarWith(.bot, [])],
            now: at(2027, 5, 10),
            calendar: bangkok,
            windowDays: 1
        )
        #expect(rings.first { $0.alarmID == gov.id }?.decision.rings == false)
        #expect(rings.first { $0.alarmID == bot.id }?.decision.rings == true)
    }

    @Test("Override rings on its Holiday only; Day Off silences an ordinary day; Day Off wins on a Holiday")
    func overrideAndDayOff() {
        // Mon 12-07 ordinary, Thu 12-10 Constitution Day, Thu 12-31 New Year's Eve, Fri 01-01 New Year's Day.
        let cal = government([
            (LocalDate(2026, 12, 10), "Constitution Day"),
            (LocalDate(2026, 12, 31), "New Year's Eve"),
            (LocalDate(2027, 1, 1), "New Year's Day"),
        ])
        var a = alarm(7, 0, on: [.monday, .thursday, .friday])
        a.overrides = [LocalDate(2026, 12, 10), LocalDate(2027, 1, 1)]
        a.daysOff = [LocalDate(2026, 12, 7), LocalDate(2027, 1, 1)]
        let rings = planRings(alarms: [a], calendars: [cal], now: at(2026, 12, 6), calendar: bangkok, windowDays: 30)
        let decisions = Dictionary(uniqueKeysWithValues: rings.map { ($0.localDate, $0.decision) })

        let constitution = cal.holiday(on: LocalDate(2026, 12, 10))!
        let newYearsEve = cal.holiday(on: LocalDate(2026, 12, 31))!
        #expect(decisions[LocalDate(2026, 12, 7)] == .skipDayOff)
        #expect(decisions[LocalDate(2026, 12, 10)] == .ringOverride(constitution))
        #expect(decisions[LocalDate(2026, 12, 31)] == .skipHoliday(newYearsEve))
        #expect(decisions[LocalDate(2027, 1, 1)] == .skipDayOff)
        #expect(decisions[LocalDate(2026, 12, 11)] == .ring)
        #expect(PlannedRing.Decision.ringOverride(constitution).rings)
        #expect(!PlannedRing.Decision.skipDayOff.rings)

        a.overrides = []
        let restored = planRings(alarms: [a], calendars: [cal], now: at(2026, 12, 6), calendar: bangkok, windowDays: 30)
        #expect(restored.first { $0.localDate == LocalDate(2026, 12, 10) }?.decision == .skipHoliday(constitution))
    }

    @Test("A substitution day is Skipped like any Holiday; the weekend Holiday it replaces Skips weekend Alarms")
    func substitutionDay() {
        // Sat 2026-12-05 Father's Day, substituted on Mon 2026-12-07.
        let cal = government([
            (LocalDate(2026, 12, 5), "Father's Day"),
            (LocalDate(2026, 12, 7), "Substitution for Father's Day"),
        ])
        let rings = planRings(alarms: [alarm(7, 0, on: [.saturday, .monday, .tuesday])], calendars: [cal],
                              now: at(2026, 12, 4), calendar: bangkok, windowDays: 5)
        #expect(rings.map(\.localDate) == [LocalDate(2026, 12, 5), LocalDate(2026, 12, 7), LocalDate(2026, 12, 8)])
        #expect(rings.map(\.decision.rings) == [false, false, true])
    }

    @Test("One-time Alarm rings once on its pinned date, even on a Holiday; Day Off still applies")
    func oneTimeAlarm() {
        let cal = government([(LocalDate(2026, 12, 10), "Constitution Day")])
        var onHoliday = alarm(7, 0, on: [])
        onHoliday.oneTimeDate = LocalDate(2026, 12, 10)
        var dayOff = alarm(8, 0, on: [])
        dayOff.oneTimeDate = LocalDate(2026, 12, 11)
        dayOff.daysOff = [LocalDate(2026, 12, 11)]
        var passed = alarm(9, 0, on: [])
        passed.oneTimeDate = LocalDate(2026, 12, 5)

        let rings = planRings(alarms: [onHoliday, dayOff, passed], calendars: [cal],
                              now: at(2026, 12, 7), calendar: bangkok, windowDays: 30)
        #expect(rings.map(\.date) == [at(2026, 12, 10, 7), at(2026, 12, 11, 8)])
        #expect(rings.map(\.decision) == [.ring, .skipDayOff])
    }

    @Test("pinningOneTime picks today if the time is still ahead, otherwise tomorrow")
    func pinning() {
        let a = alarm(7, 0, on: [])
        #expect(a.pinningOneTime(now: at(2026, 12, 7, 6, 59), calendar: bangkok).oneTimeDate == LocalDate(2026, 12, 7))
        #expect(a.pinningOneTime(now: at(2026, 12, 7, 7, 0), calendar: bangkok).oneTimeDate == LocalDate(2026, 12, 8))
        #expect(alarm(7, 0, on: [.monday]).pinningOneTime(now: at(2026, 12, 7), calendar: bangkok).oneTimeDate == nil)
    }

    @Test("Uncovered Date rings and is flagged; covered years still Skip")
    func uncoveredDate() {
        // Government data covers 2026 only; Fri 2027-01-01 is uncovered.
        let cal = government([(LocalDate(2026, 12, 31), "New Year's Eve")], years: [2026])
        let rings = planRings(alarms: [alarm(7, 0, on: [.thursday, .friday])], calendars: [cal],
                              now: at(2026, 12, 30), calendar: bangkok, windowDays: 3)
        #expect(rings.map(\.decision) == [.skipHoliday(cal.holiday(on: LocalDate(2026, 12, 31))!), .ringUncovered])
        #expect(PlannedRing.Decision.ringUncovered.rings)
    }

    @Test("A Buddhist-era device calendar (Thai region default) still matches Gregorian Holiday dates")
    func buddhistDeviceCalendar() {
        var buddhist = Calendar(identifier: .buddhist)
        buddhist.timeZone = bangkok.timeZone
        let cal = government([(LocalDate(2026, 12, 10), "Constitution Day")])
        let a = alarm(7, 0, on: [.thursday])
        let rings = planRings(alarms: [a], calendars: [cal], now: at(2026, 12, 7), calendar: buddhist, windowDays: 7)
        #expect(rings.map(\.localDate) == [LocalDate(2026, 12, 10)])
        #expect(rings.map(\.decision.rings) == [false])

        var once = alarm(7, 0, on: [])
        once = once.pinningOneTime(now: at(2026, 12, 7), calendar: buddhist)
        #expect(once.oneTimeDate == LocalDate(2026, 12, 7))
        #expect(LocalDate(2026, 12, 7).startOfDay(in: buddhist) == at(2026, 12, 7))
    }

    @Test("alarmRequests schedules only rings, skips Holidays, titles by label, and marks only the last ring")
    func requestsFromPlan() {
        // Mon 2026-12-07 .. Fri 12-11; Thu 12-10 is Constitution Day.
        let cal = government([(LocalDate(2026, 12, 10), "Constitution Day")])
        let labelled = alarm(7, 0, on: [.monday, .thursday])
        let plain = alarm(8, 0, on: [.tuesday])
        let plan = planRings(alarms: [labelled, plain], calendars: [cal],
                             now: at(2026, 12, 6), calendar: bangkok, windowDays: 6)
        let requests = alarmRequests(
            from: plan, labels: [labelled.id: "Work", plain.id: nil],
            defaultTitle: "Alarm", lastRingNote: "Open the app"
        )
        // Thu 12-10 is Skipped, so only Mon 07:00 and Tue 08:00 remain.
        #expect(requests == [
            AlarmRequest(alarmID: labelled.id, date: at(2026, 12, 7, 7), title: "Work"),
            AlarmRequest(alarmID: plain.id, date: at(2026, 12, 8, 8), title: "Alarm · Open the app"),
        ])
        #expect(alarmRequests(from: [], labels: [:], defaultTitle: "Alarm", lastRingNote: "x").isEmpty)
    }

    @Test("Excludes Occurrences already past and disabled Alarms; window ends after windowDays")
    func windowBounds() {
        // Mon 2026-12-07 08:00: today's 07:00 has passed; window ends Mon 12-14 08:00.
        let rings = planRings(
            alarms: [alarm(7, 0, on: [.monday]), alarm(9, 0, on: [.monday], enabled: false)],
            calendars: [government([])],
            now: at(2026, 12, 7, 8),
            calendar: bangkok,
            windowDays: 7
        )
        #expect(rings.map(\.date) == [at(2026, 12, 14, 7)])
    }
}

@Test func nextRingingOccurrenceHonorsHolidaysOverridesAndDaysOff() {
    let now = at(2026, 12, 7)
    let monday = LocalDate(2026, 12, 7)
    let tuesday = LocalDate(2026, 12, 8)
    let calendars = [government([(monday, "Holiday")])]
    var repeating = alarm()

    #expect(nextRingingOccurrence(for: repeating, calendars: [government([])], now: now, calendar: bangkok)?.localDate == monday)
    #expect(nextRingingOccurrence(for: repeating, calendars: calendars, now: now, calendar: bangkok)?.localDate == tuesday)
    repeating.overrides.insert(monday)
    #expect(nextRingingOccurrence(for: repeating, calendars: calendars, now: now, calendar: bangkok)?.localDate == monday)
    repeating.daysOff.insert(monday)
    #expect(nextRingingOccurrence(for: repeating, calendars: calendars, now: now, calendar: bangkok)?.localDate == tuesday)
}

@Test func nextRingingOccurrenceUsesOneTimeDateAndReturnsNilForAnEmptyWindow() {
    let now = at(2026, 12, 7)
    let monday = LocalDate(2026, 12, 7)
    let calendars = [government([(monday, "Holiday")])]
    let once = alarm(on: []).pinningOneTime(now: now, calendar: bangkok)

    #expect(nextRingingOccurrence(for: once, calendars: calendars, now: now, calendar: bangkok)?.localDate == monday)
    #expect(nextRingingOccurrence(for: once, calendars: calendars, now: at(2026, 12, 7, 7), calendar: bangkok) == nil)

    var repeating = alarm(on: [.monday])
    repeating.daysOff = Set([7, 14, 21, 28].map { LocalDate(2026, 12, $0) } + [LocalDate(2027, 1, 4)])
    #expect(nextRingingOccurrence(for: repeating, calendars: calendars, now: now, calendar: bangkok) == nil)
}

@Test func weekdayTimesFeedTheSamePlannerAndRespectWindowAndSkips() {
    let now = at(2026, 12, 7)
    let friday = LocalDate(2026, 12, 11)
    let calendars = [government([(friday, "Holiday")])]
    var repeating = alarm(6, 30)
    let original = planRings(alarms: [repeating], calendars: calendars, now: now, calendar: bangkok)
    repeating.weekdayTimes = [.friday: AlarmTime(hour: 7, minute: 30), .monday: repeating.mainTime]
    #expect(repeating.weekdayExceptions == [.friday: AlarmTime(hour: 7, minute: 30)])

    var plan = planRings(alarms: [repeating], calendars: calendars, now: now, calendar: bangkok)
    #expect(plan.first == original.first)
    #expect(plan.first { $0.localDate == friday }?.date == at(2026, 12, 11, 7, 30))
    #expect(plan.first { $0.localDate == friday }?.decision.rings == false)
    repeating.overrides = [friday]
    plan = planRings(alarms: [repeating], calendars: calendars, now: now, calendar: bangkok)
    #expect(plan.first { $0.localDate == friday }?.decision.rings == true)
    repeating.daysOff = [friday]
    plan = planRings(alarms: [repeating], calendars: calendars, now: now, calendar: bangkok)
    #expect(plan.first { $0.localDate == friday }?.decision == .skipDayOff)
    #expect(!planRings(alarms: [repeating], calendars: calendars, now: at(2026, 12, 10, 7), calendar: bangkok, windowDays: 1)
        .contains { $0.localDate == friday })

    repeating.repeatDays.remove(.friday)
    #expect(repeating.weekdayExceptions.isEmpty)
    repeating.repeatDays = []
    repeating = repeating.pinningOneTime(now: at(2026, 12, 10, 7), calendar: bangkok)
    #expect(planRings(alarms: [repeating], calendars: [], now: now, calendar: bangkok).first?.date == at(2026, 12, 11, 6, 30))
}
