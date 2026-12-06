import Foundation

public enum HolidayDataError: Error, Equatable, Sendable {
    case malformed
    case unsupportedSchemaVersion(Int)
    case unknownCalendar(String)
    case duplicateCalendar(HolidayCalendarID)
    case duplicateYear(HolidayCalendarID, Int)
    case insecureSource(HolidayCalendarID, Int)
    case invalidDate(String)
    case dateOutsideYear(HolidayCalendarID, Int, String)
    case emptyName(String)
    case duplicateDate(HolidayCalendarID, String)
}

/// Decodes a holiday data file (schema version 1). Any invalid entry rejects the whole file.
public func decodeHolidayData(_ data: Data) -> Result<[HolidayCalendar], HolidayDataError> {
    guard let file = try? JSONDecoder().decode(RawFile.self, from: data) else {
        return .failure(.malformed)
    }
    guard file.schemaVersion == 1 else {
        return .failure(.unsupportedSchemaVersion(file.schemaVersion))
    }
    do {
        var seen = Set<HolidayCalendarID>()
        let calendars = try file.calendars.map { (raw: RawCalendar) throws(HolidayDataError) -> HolidayCalendar in
            let calendar = try validated(raw)
            guard seen.insert(calendar.id).inserted else { throw .duplicateCalendar(calendar.id) }
            return calendar
        }
        return .success(calendars)
    } catch {
        return .failure(error)
    }
}

// MARK: - Wire format

private struct RawFile: Decodable {
    let schemaVersion: Int
    let calendars: [RawCalendar]
}

private struct RawCalendar: Decodable {
    let id: String
    let years: [RawYear]
}

private struct RawYear: Decodable {
    let year: Int
    let source: String
    let holidays: [RawHoliday]
}

private struct RawHoliday: Decodable {
    let date: String
    let nameTH: String
    let nameEN: String
}

private func validated(_ raw: RawCalendar) throws(HolidayDataError) -> HolidayCalendar {
    guard let id = HolidayCalendarID(rawValue: raw.id) else { throw .unknownCalendar(raw.id) }
    var seenYears = Set<Int>()
    let years = try raw.years.map { (year: RawYear) throws(HolidayDataError) -> HolidayYear in
        guard seenYears.insert(year.year).inserted else { throw .duplicateYear(id, year.year) }
        guard let source = URL(string: year.source), source.scheme == "https", source.host() != nil else {
            throw .insecureSource(id, year.year)
        }
        var seenDates = Set<LocalDate>()
        let holidays = try year.holidays.map { (h: RawHoliday) throws(HolidayDataError) -> Holiday in
            guard let date = LocalDate(iso: h.date) else { throw .invalidDate(h.date) }
            guard date.year == year.year else { throw .dateOutsideYear(id, year.year, h.date) }
            guard seenDates.insert(date).inserted else { throw .duplicateDate(id, h.date) }
            let th = h.nameTH.trimmingCharacters(in: .whitespacesAndNewlines)
            let en = h.nameEN.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !th.isEmpty, !en.isEmpty else { throw .emptyName(h.date) }
            return Holiday(date: date, nameTH: th, nameEN: en)
        }
        return HolidayYear(year: year.year, source: source, holidays: holidays.sorted { $0.date < $1.date })
    }
    return HolidayCalendar(id: id, years: years.sorted { $0.year < $1.year })
}

extension LocalDate {
    /// Parses `yyyy-MM-dd`; nil unless the date exists in the Gregorian calendar.
    public init?(iso: String) {
        let parts = iso.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2])
        else { return nil }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "UTC")!
        let components = DateComponents(year: y, month: m, day: d)
        guard components.isValidDate(in: gregorian) else { return nil }
        self.init(y, m, d)
    }
}

/// Applies a validated update over stored data: each (calendar, year) in `incoming` replaces the
/// stored one; everything else is kept. Calendars keep stored order, new ones are appended; years are sorted.
public func merge(stored: [HolidayCalendar], incoming: [HolidayCalendar]) -> [HolidayCalendar] {
    var result = stored
    for update in incoming {
        guard let index = result.firstIndex(where: { $0.id == update.id }) else {
            result.append(update)
            continue
        }
        let replaced = Set(update.years.map(\.year))
        let years = result[index].years.filter { !replaced.contains($0.year) } + update.years
        result[index] = HolidayCalendar(id: update.id, years: years.sorted { $0.year < $1.year })
    }
    return result
}
