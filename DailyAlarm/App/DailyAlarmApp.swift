import SwiftData
import SwiftUI

@main
struct DailyAlarmApp: App {
    @State private var scheduler = RingScheduler()

    var body: some Scene {
        WindowGroup {
            AlarmListView()
                .environment(scheduler)
        }
        .modelContainer(for: AlarmRecord.self)
    }
}
