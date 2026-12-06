import Foundation

/// One system alarm to schedule: a ring from the rolling window, ready for the platform adapter.
public struct AlarmRequest: Equatable, Sendable {
    public let alarmID: UUID
    public let date: Date
    public let title: String

    public init(alarmID: UUID, date: Date, title: String) {
        self.alarmID = alarmID
        self.date = date
        self.title = title
    }
}

/// Turns a plan into the alarms to schedule: only rings, in order, titled with the Alarm's label
/// (or `defaultTitle`). The last one carries `lastRingNote`, because if the app never refills the
/// window, alarms stop after it (ADR 0001).
public func alarmRequests(
    from plan: [PlannedRing],
    labels: [UUID: String?],
    defaultTitle: String,
    lastRingNote: String
) -> [AlarmRequest] {
    let ringing = plan.filter(\.decision.rings)
    return ringing.enumerated().map { index, ring in
        var title = labels[ring.alarmID].flatMap { $0 } ?? defaultTitle
        if index == ringing.count - 1 { title += " · " + lastRingNote }
        return AlarmRequest(alarmID: ring.alarmID, date: ring.date, title: title)
    }
}
