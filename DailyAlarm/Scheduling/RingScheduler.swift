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

    private(set) var lastError: (any Error)?
    private(set) var authorizationState = AlarmManager.shared.authorizationState
    private var pending: Task<Void, Never>?

    /// Shows the system prompt. Call only after the user has seen the permission explanation.
    func requestAuthorization() async {
        _ = try? await AlarmManager.shared.requestAuthorization()
        refreshAuthorization()
    }

    /// Picks up changes the user made in Settings while the app was away.
    func refreshAuthorization() {
        authorizationState = AlarmManager.shared.authorizationState
    }

    /// Mirrors AlarmKit authorization changes for as long as the caller's task lives.
    func observeAuthorization() async {
        for await state in AlarmManager.shared.authorizationUpdates {
            authorizationState = state
        }
    }

    /// Re-plans the rolling window. Calls are serialized so cancel/schedule passes never interleave.
    /// Returns the pass so background work can wait for it.
    @discardableResult
    func replan(_ alarms: [DailyAlarmCore.Alarm], calendars: [HolidayCalendar], sounds: [UUID: AlarmSound] = [:]) -> Task<Void, Never> {
        let plan = planRings(alarms: alarms, calendars: calendars, now: .now, calendar: .current)
        let labels = Dictionary(uniqueKeysWithValues: alarms.map { ($0.id, $0.label) })
        let previous = pending
        let pass = Task {
            await previous?.value
            await self.apply(plan, labels: labels, sounds: sounds)
        }
        pending = pass
        return pass
    }

    private func apply(_ plan: [PlannedRing], labels: [UUID: String?], sounds: [UUID: AlarmSound]) async {
        let manager = AlarmManager.shared
        // Authorization is requested by the permission explanation screen, never from here.
        // The list view shows its own permission banner for this case.
        guard manager.authorizationState == .authorized else { return }
        do {
            // Replace only alarms still waiting to fire; one that is alerting, snoozed or paused
            // belongs to an Occurrence already past and must keep running.
            for existing in try manager.alarms where existing.state == .scheduled {
                try manager.cancel(id: existing.id)
            }
            let requests = alarmRequests(
                from: plan, labels: labels,
                defaultTitle: String(localized: "Alarm"),
                lastRingNote: String(localized: "Open DailyAlarm to keep alarms going")
            )
            for request in requests {
                _ = try await manager.schedule(id: UUID(), configuration: Self.configuration(for: request, sound: sounds[request.alarmID] ?? .classic))
            }
            lastError = nil
        } catch {
            lastError = error
        }
    }

    nonisolated private static func configuration(for request: AlarmRequest, sound: AlarmSound) -> AlarmManager.AlarmConfiguration<DailyAlarmMetadata> {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: request.title),
            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz"),
            secondaryButtonBehavior: .countdown
        )
        return AlarmManager.AlarmConfiguration(
            countdownDuration: AlarmKit.Alarm.CountdownDuration(preAlert: nil, postAlert: Self.snoozeDuration),
            schedule: .fixed(request.date),
            attributes: AlarmAttributes(
                presentation: AlarmPresentation(alert: alert),
                metadata: DailyAlarmMetadata(),
                tintColor: .orange
            ),
            sound: .named(sound.filename)
        )
    }
}
