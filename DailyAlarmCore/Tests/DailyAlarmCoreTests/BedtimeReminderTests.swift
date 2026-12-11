import DailyAlarmCore
import Foundation
import Testing

@Test func bedtimeFollowsTheNextRealRingAndIncludesItsLabel() {
    var work = alarm()
    work.label = "Work"
    let sunday = at(2026, 12, 6, 20)
    let holiday = LocalDate(2026, 12, 7)
    let calendars = [government([(holiday, "Holiday")])]
    func reminder(_ now: Date, _ alarms: [Alarm], calendars: [HolidayCalendar] = []) -> BedtimeReminder? {
        let plan = planRings(alarms: alarms, calendars: calendars, now: now, calendar: bangkok)
        return bedtimeReminder(plan: plan, alarms: alarms, sleepMinutes: 480, now: now)
    }

    let standard = reminder(sunday, [work])
    #expect(standard?.date == at(2026, 12, 6, 23))
    #expect(standard?.label == "Work")
    #expect(reminder(sunday, [work], calendars: calendars)?.date == at(2026, 12, 7, 23))
    #expect(reminder(at(2026, 12, 6, 23, 1), [work]) == nil)
    #expect(reminder(sunday, [alarm(enabled: false)]) == nil)

    work.daysOff = [holiday]
    #expect(reminder(sunday, [work])?.ring.date == at(2026, 12, 8, 7))
}
