import Foundation
import Testing
import DailyAlarmCore

private func file(_ calendars: String, version: Int = 1) -> Data {
    Data(#"{ "schemaVersion": \#(version), "calendars": [\#(calendars)] }"#.utf8)
}

private let validBOT = #"""
{ "id": "bot", "years": [ { "year": 2026, "source": "https://www.bot.or.th/x.pdf",
  "holidays": [ { "date": "2026-01-01", "nameTH": "วันขึ้นปีใหม่", "nameEN": "New Year's Day" } ] } ] }
"""#

@Suite("decodeHolidayData")
struct HolidayDataTests {
    @Test("decodes a valid file into Holiday Calendars")
    func validFile() throws {
        let calendars = try decodeHolidayData(file(validBOT)).get()
        #expect(calendars == [
            HolidayCalendar(id: .bot, years: [
                HolidayYear(year: 2026, source: URL(string: "https://www.bot.or.th/x.pdf")!, holidays: [
                    Holiday(date: LocalDate(2026, 1, 1), nameTH: "วันขึ้นปีใหม่", nameEN: "New Year's Day"),
                ]),
            ]),
        ])
    }

    private static func year(
        _ holidays: String, source: String = "https://www.bot.or.th/x.pdf"
    ) -> String {
        #"{ "year": 2026,"source": "\#(source)", "holidays": [\#(holidays)] }"#
    }

    private static func holiday(_ date: String = "2026-01-01", th: String = "ก", en: String = "A") -> String {
        #"{ "date": "\#(date)", "nameTH": "\#(th)", "nameEN": "\#(en)" }"#
    }

    private static func calendar(_ id: String = "bot", _ years: String...) -> String {
        #"{ "id": "\#(id)", "years": [\#(years.joined(separator: ","))] }"#
    }

    static let invalidFiles: [(String, Data, HolidayDataError)] = [
        ("not JSON", Data("nope".utf8), .malformed),
        ("missing field", file(#"{ "id": "bot" }"#), .malformed),
        ("schema version 2", file(validBOT, version: 2), .unsupportedSchemaVersion(2)),
        ("unknown calendar id", file(calendar("kbank", year(holiday()))), .unknownCalendar("kbank")),
        ("duplicate calendar id", file(validBOT + "," + validBOT), .duplicateCalendar(.bot)),
        ("duplicate year", file(calendar("bot", year(holiday()), year(holiday()))), .duplicateYear(.bot, 2026)),
        ("non-https source", file(calendar("bot", year(holiday(), source: "http://www.bot.or.th/x.pdf"))), .insecureSource(.bot, 2026)),
        ("date that does not exist", file(calendar("bot", year(holiday("2026-02-30")))), .invalidDate("2026-02-30")),
        ("date not ISO", file(calendar("bot", year(holiday("1/1/2026")))), .invalidDate("1/1/2026")),
        ("date outside its year", file(calendar("bot", year(holiday("2027-01-01")))), .dateOutsideYear(.bot, 2026, "2027-01-01")),
        ("empty Thai name", file(calendar("bot", year(holiday(th: " ")))), .emptyName("2026-01-01")),
        ("empty English name", file(calendar("bot", year(holiday(en: "")))), .emptyName("2026-01-01")),
        ("duplicate date", file(calendar("bot", year(holiday() + "," + holiday()))), .duplicateDate(.bot, "2026-01-01")),
    ]

    @Test("bundled holiday file decodes and covers the published calendar-years")
    func bundledFile() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "DailyAlarm/Resources/holidays.json")
        let calendars = try decodeHolidayData(Data(contentsOf: url)).get()
        let covered = Set(calendars.flatMap { c in c.years.map { "\(c.id.rawValue) \($0.year)" } })
        // Thai Government 2027 is not yet announced by the Cabinet (as of 2026-12): an Uncovered year.
        #expect(covered == ["thaiGovernment 2026", "bot 2026", "bot 2027", "oic 2026", "oic 2027"])
        #expect(calendars.allSatisfy { $0.years.allSatisfy { $0.holidays.count >= 15 } })
        // Weekend-dated Holidays must be listed too, not only their weekday substitutes:
        // 5 December (Father's Day) is a Holiday in every calendar-year, and falls on a weekend in 2026 and 2027.
        for calendar in calendars {
            for year in calendar.years {
                #expect(calendar.holiday(on: LocalDate(year.year, 12, 5)) != nil, "\(calendar.id) \(year.year) lacks 5 Dec")
            }
        }
    }

    @Test("end to end with the bundled data: a weekday Alarm skips exactly the real December 2026 Holidays in every calendar")
    func bundledDataEndToEnd() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "DailyAlarm/Resources/holidays.json")
        let calendars = try decodeHolidayData(Data(contentsOf: url)).get()
        var bangkok = Calendar(identifier: .gregorian)
        bangkok.timeZone = TimeZone(identifier: "Asia/Bangkok")!
        let start = bangkok.date(from: DateComponents(year: 2026, month: 12, day: 7))!   // Monday

        for id in [HolidayCalendarID.thaiGovernment, .bot, .oic] {
            let alarm = Alarm(id: UUID(), hour: 7, minute: 0, repeatDays: Weekday.workdays,
                              label: nil, calendarID: id, isEnabled: true)
            let plan = planRings(alarms: [alarm], calendars: calendars, now: start, calendar: bangkok, windowDays: 30)
            let skipped = plan.filter { !$0.decision.rings }.map(\.localDate)
            // 7 Dec substitution for Father's Day, 10 Dec Constitution Day, 16 Dec Queen Sirikit's cremation, 31 Dec.
            // (The window also reaches 1 Jan 2027, which BOT and OIC publish and Thai Government does not yet.)
            #expect(skipped.filter { $0.year == 2026 } == [LocalDate(2026, 12, 7), LocalDate(2026, 12, 10),
                                                          LocalDate(2026, 12, 16), LocalDate(2026, 12, 31)], "\(id)")
            // What reaches the system scheduler never includes a Skipped day.
            let requests = alarmRequests(from: plan, labels: [:], defaultTitle: "Alarm", lastRingNote: "x")
            #expect(requests.count == plan.count - skipped.count, "\(id)")
            #expect(!requests.contains { skipped.contains(LocalDate($0.date, in: bangkok)) }, "\(id)")
        }

        // 1 Jan 2027: BOT and OIC publish it; Thai Government 2027 is not announced, so it is an Uncovered Date and rings.
        let newYear = bangkok.date(from: DateComponents(year: 2027, month: 1, day: 1))!
        for (id, expected) in [(HolidayCalendarID.bot, false), (.oic, false), (.thaiGovernment, true)] {
            let alarm = Alarm(id: UUID(), hour: 7, minute: 0, repeatDays: [.friday],
                              label: nil, calendarID: id, isEnabled: true)
            let plan = planRings(alarms: [alarm], calendars: calendars, now: newYear, calendar: bangkok, windowDays: 1)
            #expect(plan.map(\.decision.rings) == [expected], "\(id) 2027-01-01")
        }
    }

    @Test("merge: incoming replaces each (calendar, year) it contains; other years and calendars are kept")
    func mergeData() {
        let src = URL(string: "https://example.org/a.pdf")!
        func year(_ y: Int, _ names: String...) -> HolidayYear {
            HolidayYear(year: y, source: src, holidays: names.enumerated().map {
                Holiday(date: LocalDate(y, 1, $0.offset + 1), nameTH: $0.element, nameEN: $0.element)
            })
        }
        let stored = [
            HolidayCalendar(id: .thaiGovernment, years: [year(2026, "old26")]),
            HolidayCalendar(id: .bot, years: [year(2026, "bot26"), year(2027, "bot27-old")]),
        ]
        let incoming = [
            HolidayCalendar(id: .bot, years: [year(2027, "bot27-new", "bot27-sub")]),
            HolidayCalendar(id: .oic, years: [year(2027, "oic27")]),
        ]
        #expect(merge(stored: stored, incoming: incoming) == [
            HolidayCalendar(id: .thaiGovernment, years: [year(2026, "old26")]),
            HolidayCalendar(id: .bot, years: [year(2026, "bot26"), year(2027, "bot27-new", "bot27-sub")]),
            HolidayCalendar(id: .oic, years: [year(2027, "oic27")]),
        ])
    }

    @Test("rejects the whole file on any invalid entry", arguments: invalidFiles)
    func rejects(_ name: String, data: Data, expected: HolidayDataError) {
        #expect(decodeHolidayData(data) == .failure(expected), "\(name)")
    }
}
