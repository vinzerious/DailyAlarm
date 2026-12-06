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
    /// Returns the pass so background work can wait for it.
    @discardableResult
    func replan(_ alarms: [DailyAlarmCore.Alarm], calendars: [HolidayCalendar]) -> Task<Void, Never> {
        let plan = planRings(alarms: alarms, calendars: calendars, now: .now, calendar: .current)
        let labels = Dictionary(uniqueKeysWithValues: alarms.map { ($0.id, $0.label) })
        let previous = pending
        let pass = Task {
            await previous?.value
            await self.apply(plan, labels: labels)
        }
        pending = pass
        return pass
    }

    /// Turns off spent One-time Alarms, then re-plans every Alarm.
    @discardableResult
    func replan(_ records: [AlarmRecord], holidays: HolidayStore) -> Task<Void, Never> {
        records.filter(\.isSpentOneTime).forEach { $0.isEnabled = false }
        return replan(records.map(\.core), calendars: holidays.calendars)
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
            let ringing = plan.filter(\.decision.rings)
            for ring in ringing {
                var title = labels[ring.alarmID].flatMap { $0 } ?? String(localized: "Alarm")
                // Last ring in the window: if the app never refills it, alarms stop after this (ADR 0001).
                if ring == ringing.last {
                    title += " · " + String(localized: "Open DailyAlarm to keep alarms going")
                }
                _ = try await manager.schedule(id: UUID(), configuration: Self.configuration(for: ring, title: title))
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    nonisolated private static func configuration(for ring: PlannedRing, title: String) -> AlarmManager.AlarmConfiguration<DailyAlarmMetadata> {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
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
