import BackgroundTasks
import SwiftData
import SwiftUI

@main
struct DailyAlarmApp: App {
    nonisolated static let refreshTaskID = "dev.vinztudio.DailyAlarm.refresh"

    @State private var scheduler = RingScheduler.shared
    @State private var holidays = HolidayStore()
    @State private var bedtime = BedtimeNotifications()
    @Environment(\.scenePhase) private var scenePhase
    private let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: AlarmRecord.self)
        } catch {
            fatalError("Cannot open the alarm store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            AlarmListView()
                .environment(scheduler)
                .environment(holidays)
                .environment(bedtime)
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { Self.scheduleRefresh() }
        }
        // Keeps the rolling window full while the app isn't opened (ADR 0001).
        .backgroundTask(.appRefresh(Self.refreshTaskID)) {
            await refreshInBackground()
            Self.scheduleRefresh()
        }
    }

    @MainActor
    private func refreshInBackground() async {
        await holidays.refresh()
        let records = (try? container.mainContext.fetch(FetchDescriptor<AlarmRecord>())) ?? []
        let alarms = records.retiringSpentOneTimes()
        let alarmPass = scheduler.replan(alarms, calendars: holidays.calendars)
        let bedtimePass = bedtime.update(alarms: alarms, calendars: holidays.calendars)
        await alarmPass.value
        await bedtimePass.value
        try? container.mainContext.save()
    }

    nonisolated private static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = .now.addingTimeInterval(12 * 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}
