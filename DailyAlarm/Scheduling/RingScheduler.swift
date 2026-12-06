import AlarmKit
import DailyAlarmCore
import Foundation
import Observation
import SwiftUI

struct DailyAlarmMetadata: AlarmMetadata {}

/// Thin AlarmKit adapter: turns planned rings into fixed-date system alarms (ADR 0001).
@MainActor
@Observable
final class RingScheduler {
    nonisolated static let snoozeDuration: TimeInterval = 9 * 60

    private(set) var lastError: String?
    private var pending: Task<Void, Never>?

    /// Re-plans the rolling window. Calls are serialized so cancel/schedule passes never interleave.
    func replan(_ alarms: [DailyAlarmCore.Alarm], calendars: [HolidayCalendar] = SampleHolidays.calendars) {
        let plan = planRings(alarms: alarms, calendars: calendars, now: .now, calendar: .current)
        let labels = Dictionary(uniqueKeysWithValues: alarms.map { ($0.id, $0.label) })
        let previous = pending
        pending = Task {
            await previous?.value
            await self.apply(plan, labels: labels)
        }
    }

    private func apply(_ plan: [PlannedRing], labels: [UUID: String?]) async {
        let manager = AlarmManager.shared
        do {
            if manager.authorizationState == .notDetermined {
                _ = try await manager.requestAuthorization()
            }
            guard manager.authorizationState == .authorized else {
                lastError = String(localized: "Alarm permission is off. Enable it in Settings.")
                return
            }
            for existing in try manager.alarms {
                try manager.cancel(id: existing.id)
            }
            for ring in plan where ring.decision.rings {
                let title = labels[ring.alarmID].flatMap { $0 }
                _ = try await manager.schedule(id: UUID(), configuration: Self.configuration(for: ring, title: title))
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    nonisolated private static func configuration(for ring: PlannedRing, title: String?) -> AlarmManager.AlarmConfiguration<DailyAlarmMetadata> {
        let alert = AlarmPresentation.Alert(
            title: title.map { LocalizedStringResource(stringLiteral: $0) } ?? "Alarm",
            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz"),
            secondaryButtonBehavior: .countdown
        )
        return AlarmManager.AlarmConfiguration(
            countdownDuration: AlarmKit.Alarm.CountdownDuration(preAlert: nil, postAlert: Self.snoozeDuration),
            schedule: .fixed(ring.date),
            attributes: AlarmAttributes(
                presentation: AlarmPresentation(alert: alert),
                metadata: DailyAlarmMetadata(),
                tintColor: .orange
            )
        )
    }
}
