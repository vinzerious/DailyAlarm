import DailyAlarmCore
import Foundation
import SwiftData

/// Persisted Alarm. Maps to the core `Alarm` used for planning.
@Model
final class AlarmRecord {
    @Attribute(.unique) var id: UUID
    var hour: Int
    var minute: Int
    var repeatDayValues: [Int]
    var label: String?
    var calendarIDValue: String
    var isEnabled: Bool
    var createdAt: Date

    init(hour: Int = 7, minute: Int = 0, repeatDays: Set<Weekday> = Weekday.workdays) {
        self.id = UUID()
        self.hour = hour
        self.minute = minute
        self.repeatDayValues = repeatDays.map(\.rawValue).sorted()
        self.label = nil
        self.calendarIDValue = HolidayCalendarID.thaiGovernment.rawValue
        self.isEnabled = true
        self.createdAt = .now
    }

    var repeatDays: Set<Weekday> {
        get { Set(repeatDayValues.compactMap(Weekday.init(rawValue:))) }
        set { repeatDayValues = newValue.map(\.rawValue).sorted() }
    }

    var calendarID: HolidayCalendarID {
        get { HolidayCalendarID(rawValue: calendarIDValue) ?? .thaiGovernment }
        set { calendarIDValue = newValue.rawValue }
    }

    var core: DailyAlarmCore.Alarm {
        DailyAlarmCore.Alarm(
            id: id, hour: hour, minute: minute, repeatDays: repeatDays,
            label: label?.isEmpty == true ? nil : label,
            calendarID: calendarID, isEnabled: isEnabled
        )
    }
}
