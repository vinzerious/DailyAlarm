import Foundation

public struct BedtimeReminder: Equatable, Sendable {
    public let date: Date
    public let ring: PlannedRing
    public let label: String?
}

public func bedtimeReminder(
    plan: [PlannedRing], alarms: [Alarm], sleepMinutes: Int, now: Date
) -> BedtimeReminder? {
    guard let ring = plan.first(where: { $0.decision.rings && $0.date > now }) else { return nil }
    let date = ring.date.addingTimeInterval(-Double(sleepMinutes) * 60)
    guard date > now else { return nil }
    return BedtimeReminder(date: date, ring: ring, label: alarms.first { $0.id == ring.alarmID }?.label)
}
