import SwiftData
import SwiftUI

@main
struct DailyAlarmApp: App {
    @State private var scheduler = RingScheduler()
    @State private var holidays = HolidayStore()

    var body: some Scene {
        WindowGroup {
            AlarmListView()
                .environment(scheduler)
                .environment(holidays)
        }
        .modelContainer(for: AlarmRecord.self)
    }
}
