import DailyAlarmCore
import Testing

@Test func snoozeLimitResetsForEachOccurrenceAndDecrementsForEachReRing() {
    let original = SnoozeLimit.two.remaining
    let first = SnoozeLimit.afterSnoozing(original)
    let second = SnoozeLimit.afterSnoozing(first)
    #expect(SnoozeLimit.permits(original))
    #expect(SnoozeLimit.permits(first))
    #expect(!SnoozeLimit.permits(second))
    #expect(!SnoozeLimit.permits(SnoozeLimit.none.remaining))
    #expect(SnoozeLimit.permits(SnoozeLimit.afterSnoozing(SnoozeLimit.unlimited.remaining)))
    #expect(SnoozeLimit.two.remaining == 2)
}
