import DailyAlarmCore
import Foundation

/// Minimal Thai Government sample for the walking skeleton.
/// Replaced by the bundled holiday file in ticket 03.
enum SampleHolidays {
    static let calendars: [HolidayCalendar] = [
        HolidayCalendar(id: .thaiGovernment, years: [
            HolidayYear(year: 2026, source: URL(string: "https://www.soc.go.th")!, holidays: [
                Holiday(date: LocalDate(2026, 12, 10), nameTH: "วันรัฐธรรมนูญ", nameEN: "Constitution Day"),
                Holiday(date: LocalDate(2026, 12, 31), nameTH: "วันสิ้นปี", nameEN: "New Year's Eve"),
            ]),
            HolidayYear(year: 2027, source: URL(string: "https://www.soc.go.th")!, holidays: [
                Holiday(date: LocalDate(2027, 1, 1), nameTH: "วันขึ้นปีใหม่", nameEN: "New Year's Day"),
            ]),
        ]),
    ]
}
