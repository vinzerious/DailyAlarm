import DailyAlarmCore
import Testing

@Test func missingAndUnknownAlarmSoundsUseClassic() {
    #expect(AlarmSound(storedValue: nil) == .classic)
    #expect(AlarmSound(storedValue: "unknown") == .classic)
    #expect(AlarmSound(storedValue: "soft-bells") == .softBells)
}
