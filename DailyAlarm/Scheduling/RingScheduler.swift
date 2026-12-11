import AlarmKit
import AppIntents
import DailyAlarmCore
import Foundation
import Observation
import SwiftUI

struct DailyAlarmMetadata: AlarmMetadata {}

struct MathDismissalRing: Identifiable {
    let id: UUID
    let alarmID: UUID
    let title: String
}

/// Thin AlarmKit adapter: turns planned rings into fixed-date system alarms (ADR 0001).
@MainActor
@Observable
final class RingScheduler {
    static let shared = RingScheduler()

    private(set) var lastError: (any Error)?
    private(set) var authorizationState = AlarmManager.shared.authorizationState
    private(set) var mathDismissal: MathDismissalRing?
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
    func replan(_ alarms: [DailyAlarmCore.Alarm], calendars: [HolidayCalendar]) -> Task<Void, Never> {
        let labels = Dictionary(uniqueKeysWithValues: alarms.map { ($0.id, $0.label) })
        let mathAlarmIDs = Set(alarms.filter { $0.requiresMathDismissal == true }.map(\.id))
        let previous = pending
        let pass = Task {
            await previous?.value
            let plan = planRings(alarms: alarms, calendars: calendars, now: .now, calendar: .current)
            await self.apply(plan, labels: labels, mathAlarmIDs: mathAlarmIDs)
        }
        pending = pass
        return pass
    }

    func snooze(systemID: UUID, alarmID: UUID, title: String, requiresMath: Bool = false) async throws {
        let request = SnoozedRing.request(alarmID: alarmID, title: title, now: .now)
        let previous = pending
        let pass = Task {
            await previous?.value
            let manager = AlarmManager.shared
            do {
                guard try manager.alarms.contains(where: { $0.id == systemID && $0.state == .alerting }) else {
                    return
                }
                let newID = SnoozedRing.systemID()
                do {
                    _ = try await manager.schedule(id: newID, configuration: Self.configuration(for: request, systemID: newID, requiresMath: requiresMath))
                } catch AlarmManager.AlarmError.maximumLimitReached {
                    // Free the alert's slot if the rolling window has filled AlarmKit's capacity.
                    try manager.stop(id: systemID)
                    _ = try await manager.schedule(id: newID, configuration: Self.configuration(for: request, systemID: newID, requiresMath: requiresMath))
                    return
                }
                do {
                    try manager.stop(id: systemID)
                } catch {
                    // Stop may have been tapped while the replacement was being scheduled.
                    try manager.cancel(id: newID)
                    throw error
                }
            } catch {
                lastError = error
                throw error
            }
        }
        pending = Task { _ = await pass.result }
        try await pass.value
    }

    func openMathDismissal(_ ring: MathDismissalRing) {
        guard isAlerting(ring.id) else { return }
        mathDismissal = ring
    }

    func closeMathDismissal() {
        mathDismissal = nil
    }

    func stopMathDismissal(_ ring: MathDismissalRing) throws {
        if isAlerting(ring.id) { try AlarmManager.shared.stop(id: ring.id) }
        if mathDismissal?.id == ring.id { closeMathDismissal() }
    }

    func observeMathDismissal(_ ring: MathDismissalRing) async {
        if !isAlerting(ring.id) {
            if mathDismissal?.id == ring.id { closeMathDismissal() }
            return
        }
        for await alarms in AlarmManager.shared.alarmUpdates {
            guard !alarms.contains(where: { $0.id == ring.id && $0.state == .alerting }) else { continue }
            if mathDismissal?.id == ring.id { closeMathDismissal() }
            return
        }
    }

    private func isAlerting(_ id: UUID) -> Bool {
        (try? AlarmManager.shared.alarms.contains { $0.id == id && $0.state == .alerting }) == true
    }

    private func apply(_ plan: [PlannedRing], labels: [UUID: String?], mathAlarmIDs: Set<UUID>) async {
        let manager = AlarmManager.shared
        // Authorization is requested by the permission explanation screen, never from here.
        // The list view shows its own permission banner for this case.
        guard manager.authorizationState == .authorized else { return }
        do {
            // Replace only alarms still waiting to fire; one that is alerting, snoozed or paused
            // belongs to an Occurrence already past and must keep running.
            for existing in try manager.alarms
                where existing.state == .scheduled && !SnoozedRing.contains(systemID: existing.id) {
                try manager.cancel(id: existing.id)
            }
            let requests = alarmRequests(
                from: plan, labels: labels,
                defaultTitle: String(localized: "Alarm"),
                lastRingNote: String(localized: "Open DailyAlarm to keep alarms going")
            )
            for request in requests where request.date > .now {
                let id = UUID()
                _ = try await manager.schedule(id: id, configuration: Self.configuration(for: request, systemID: id, requiresMath: mathAlarmIDs.contains(request.alarmID)))
            }
            lastError = nil
        } catch {
            lastError = error
        }
    }

    nonisolated private static func configuration(
        for request: AlarmRequest, systemID: UUID, requiresMath: Bool
    ) -> AlarmManager.AlarmConfiguration<DailyAlarmMetadata> {
        let title = LocalizedStringResource(stringLiteral: request.title)
        let snooze = requiresMath
            ? AlarmButton(text: "Open to dismiss", textColor: .white, systemImageName: "plus.forwardslash.minus")
            : AlarmButton(text: "Snooze", textColor: .white, systemImageName: "zzz")
        let intent: any LiveActivityIntent = requiresMath
            ? OpenMathDismissalIntent(systemID: systemID, request: request)
            : SnoozeAlarmIntent(systemID: systemID, request: request)
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title, secondaryButton: snooze, secondaryButtonBehavior: .custom)
        } else {
            alert = legacyAlert(title: title, snooze: snooze)
        }
        return .alarm(
            schedule: .fixed(request.date),
            attributes: AlarmAttributes(
                presentation: AlarmPresentation(alert: alert),
                metadata: DailyAlarmMetadata(),
                tintColor: .orange
            ),
            secondaryIntent: intent
        )
    }

    @available(iOS, introduced: 26.0, deprecated: 26.1)
    nonisolated private static func legacyAlert(title: LocalizedStringResource, snooze: AlarmButton) -> AlarmPresentation.Alert {
        AlarmPresentation.Alert(
            title: title,
            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: snooze,
            secondaryButtonBehavior: .custom
        )
    }
}

struct SnoozeAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Snooze"
    static let isDiscoverable = false

    @Parameter(title: "System alarm ID") var systemID: String
    @Parameter(title: "Alarm ID") var alarmID: String
    @Parameter(title: "Alarm title") var alarmTitle: String

    init() {}

    init(systemID: UUID, request: AlarmRequest) {
        self.systemID = systemID.uuidString
        self.alarmID = request.alarmID.uuidString
        self.alarmTitle = request.title
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let systemID = UUID(uuidString: systemID), let alarmID = UUID(uuidString: alarmID) {
            try await RingScheduler.shared.snooze(systemID: systemID, alarmID: alarmID, title: alarmTitle)
        }
        return .result()
    }
}

struct OpenMathDismissalIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Open to dismiss"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .foreground(.immediate)

    @Parameter(title: "System alarm ID") var systemID: String
    @Parameter(title: "Alarm ID") var alarmID: String
    @Parameter(title: "Alarm title") var alarmTitle: String

    init() {}

    init(systemID: UUID, request: AlarmRequest) {
        self.systemID = systemID.uuidString
        self.alarmID = request.alarmID.uuidString
        self.alarmTitle = request.title
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let systemID = UUID(uuidString: systemID), let alarmID = UUID(uuidString: alarmID) {
            RingScheduler.shared.openMathDismissal(MathDismissalRing(id: systemID, alarmID: alarmID, title: alarmTitle))
        }
        return .result()
    }
}
