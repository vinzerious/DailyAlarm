import DailyAlarmCore
import Foundation
import Observation

/// The Holiday Calendars the app plans against.
@MainActor
@Observable
final class HolidayStore {
    private(set) var calendars: [HolidayCalendar]

    init() {
        calendars = Self.bundled()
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
