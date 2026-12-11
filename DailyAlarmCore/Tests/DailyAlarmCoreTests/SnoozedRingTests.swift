import DailyAlarmCore
import Foundation
import Testing

@Test func snoozeKeepsAlarmIdentityAndTitleAcrossReRings() {
    let alarmID = UUID()
    let tap = Date(timeIntervalSince1970: 900)
    let first = SnoozedRing.request(alarmID: alarmID, title: "Morning · Final ring", now: tap)
    let second = SnoozedRing.request(alarmID: first.alarmID, title: first.title, now: first.date)

    #expect(first == AlarmRequest(alarmID: alarmID, date: tap.addingTimeInterval(540), title: "Morning · Final ring"))
    #expect(second == AlarmRequest(alarmID: alarmID, date: tap.addingTimeInterval(1080), title: first.title))
}

@Test func systemIDsDistinguishSnoozesFromRegularRings() throws {
    let first = SnoozedRing.systemID()
    let second = SnoozedRing.systemID()
    let restored = try #require(UUID(uuidString: first.uuidString))

    #expect(first != second)
    #expect(SnoozedRing.contains(systemID: restored))
    #expect(!SnoozedRing.contains(systemID: UUID()))
}
