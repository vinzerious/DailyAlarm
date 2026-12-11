import DailyAlarmCore
import Foundation
import Observation
import UserNotifications

@MainActor
@Observable
final class BedtimeNotifications {
    static let sleepLengths = Array(stride(from: 360, through: 600, by: 30))

    private static let notificationID = "dailyalarm.bedtime"
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard
    private let delegate = BedtimeNotificationDelegate()

    private(set) var enabled: Bool
    private(set) var sleepMinutes: Int
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    private var alarms: [DailyAlarmCore.Alarm] = []
    private var calendars: [HolidayCalendar] = []
    private var pending: Task<Void, Never>?

    init() {
        enabled = defaults.bool(forKey: "bedtime.enabled")
        let saved = defaults.integer(forKey: "bedtime.sleepMinutes")
        sleepMinutes = Self.sleepLengths.contains(saved) ? saved : 480
        center.delegate = delegate
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        defaults.set(enabled, forKey: "bedtime.enabled")
        reschedule(requestPermission: enabled)
    }

    func setSleepMinutes(_ sleepMinutes: Int) {
        self.sleepMinutes = sleepMinutes
        defaults.set(sleepMinutes, forKey: "bedtime.sleepMinutes")
        reschedule()
    }

    @discardableResult
    func update(alarms: [DailyAlarmCore.Alarm], calendars: [HolidayCalendar]) -> Task<Void, Never> {
        self.alarms = alarms
        self.calendars = calendars
        return reschedule()
    }

    @discardableResult
    private func reschedule(requestPermission: Bool = false) -> Task<Void, Never> {
        let previous = pending
        let pass = Task {
            await previous?.value
            if requestPermission && enabled {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
            authorization = await center.notificationSettings().authorizationStatus
            center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
            guard enabled, [.authorized, .provisional, .ephemeral].contains(authorization) else { return }

            let now = Date()
            let plan = planRings(alarms: alarms, calendars: calendars, now: now, calendar: .current)
            guard let reminder = bedtimeReminder(plan: plan, alarms: alarms, sleepMinutes: sleepMinutes, now: now) else {
                return
            }
            let time = String(format: "%02d:%02d", Calendar.current.component(.hour, from: reminder.ring.date),
                              Calendar.current.component(.minute, from: reminder.ring.date))
            let content = UNMutableNotificationContent()
            if let label = reminder.label, !label.isEmpty {
                content.title = String(localized: "Time for bed — next alarm \(time) (\(label))")
            } else {
                content.title = String(localized: "Time for bed — next alarm \(time)")
            }
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, reminder.date.timeIntervalSinceNow), repeats: false
            )
            let request = UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger)
            try? await center.add(request)
        }
        pending = pass
        return pass
    }
}


private final class BedtimeNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
