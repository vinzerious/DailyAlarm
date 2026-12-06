import DailyAlarmCore
import Foundation
import Observation

/// The Holiday Calendars the app plans against: bundled data, with the last valid remote
/// update merged over it per (calendar, year).
@MainActor
@Observable
final class HolidayStore {
    /// Raw URL of `DailyAlarm/Resources/holidays.json` on this repo's default branch.
    /// `nil` skips remote updates.
    static let remoteURL: URL? = URL(string: "https://raw.githubusercontent.com/vinzerious/DailyAlarm/main/DailyAlarm/Resources/holidays.json")

    private(set) var calendars: [HolidayCalendar]

    /// Keyed by app build, so a cached remote file never overrides newer data shipped in an app update;
    /// the next foreground refetches it.
    private static var cacheURL: URL {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return URL.applicationSupportDirectory.appending(path: "holidays-remote-\(build).json")
    }

    init() {
        let bundled = Self.bundled()
        if let data = try? Data(contentsOf: Self.cacheURL), case .success(let cached) = decodeHolidayData(data) {
            calendars = merge(stored: bundled, incoming: cached)
        } else {
            calendars = bundled
        }
    }

    /// Fetches the remote file; a valid one is merged in and cached, anything else is ignored
    /// so the last good data stays in use.
    func refresh() async {
        guard let url = Self.remoteURL,
              let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              case .success(let incoming) = decodeHolidayData(data)
        else { return }
        let merged = merge(stored: calendars, incoming: incoming)
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: Self.cacheURL, options: .atomic)
        if merged != calendars { calendars = merged }
    }

    /// Bundled data ships with the app and is covered by a decode test, so failure here is a build defect.
    private static func bundled() -> [HolidayCalendar] {
        guard let url = Bundle.main.url(forResource: "holidays", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              case .success(let calendars) = decodeHolidayData(data)
        else {
            assertionFailure("Bundled holidays.json missing or invalid")
            return []
        }
        return calendars
    }
}

extension Holiday {
    /// Thai name on a Thai-language device, English otherwise.
    var localizedName: String {
        Locale.current.language.languageCode == .thai ? nameTH : nameEN
    }
}

extension HolidayCalendarID {
    var displayName: LocalizedStringResource {
        switch self {
        case .thaiGovernment: "Thai Government"
        case .bot: "Bank of Thailand (BOT)"
        case .oic: "Office of Insurance Commission (OIC)"
        }
    }
}
