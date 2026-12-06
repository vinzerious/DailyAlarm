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
