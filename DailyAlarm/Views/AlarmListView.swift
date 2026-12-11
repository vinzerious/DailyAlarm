import DailyAlarmCore
import SwiftData
import SwiftUI

struct AlarmListView: View {
    @Environment(\.modelContext) private var context
    @Environment(RingScheduler.self) private var scheduler
    @Environment(HolidayStore.self) private var holidays
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Query(sort: [SortDescriptor(\AlarmRecord.hour), SortDescriptor(\AlarmRecord.minute)])
    private var records: [AlarmRecord]

    @State private var editing: AlarmRecord?
    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            List {
                if scheduler.authorizationState == .denied {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Alarm permission is off. Enable it in Settings.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                } else if scheduler.authorizationState == .authorized, let error = scheduler.lastError {
                    Label(error.localizedDescription, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
                ForEach(uncoveredYears, id: \.self) { uncovered in
                    Label(
                        "\(Text(uncovered.calendar.displayName)) holidays for \(String(uncovered.year)) are not available yet. Alarms ring normally on those days.",
                        systemImage: "calendar.badge.exclamationmark"
                    )
                    .font(.footnote)
                    .foregroundStyle(.orange)
                }
                ForEach(records) { record in
                    let next = nextRingingOccurrence(
                        for: record.core, calendars: holidays.calendars, now: .now, calendar: .current
                    )
                    NavigationLink(value: record) {
                        AlarmRow(record: record, next: next)
                    }
                    .swipeActions(edge: .leading) {
                        Button("Edit") { editing = record }
                        skipNextAction(for: record, next: next)
                    }
                    .contextMenu {
                        skipNextAction(for: record, next: next)
                    }
                }
                .onDelete { offsets in
                    offsets.map { records[$0] }.forEach(context.delete)
                }
            }
            .overlay {
                if records.isEmpty {
                    ContentUnavailableView("No Alarms", systemImage: "alarm", description: Text("Tap + to add an alarm."))
                }
            }
            .navigationTitle("DailyAlarm")
            .navigationDestination(for: AlarmRecord.self) { UpcomingView(record: $0) }
            .toolbar {
                Button("Add Alarm", systemImage: "plus") { isAdding = true }
            }
            .sheet(isPresented: $isAdding) { AlarmEditorView(record: nil) }
            .sheet(item: $editing) { AlarmEditorView(record: $0) }
        }
        // Explain before the first system prompt; the sheet closes once the user has answered.
        .sheet(isPresented: Binding(get: { scheduler.authorizationState == .notDetermined }, set: { _ in })) {
            AlarmPermissionView { Task { await scheduler.requestAuthorization() } }
        }
        .task { await scheduler.observeAuthorization() }
        // Fill the window as soon as permission is granted, here or in Settings.
        .onChange(of: scheduler.authorizationState) { _, state in
            if state == .authorized { replan() }
        }
        // Re-plan on launch and whenever any Alarm or the holiday data changes.
        .task(id: PlanInput(alarms: records.map(\.core), calendars: holidays.calendars)) {
            replan()
        }
        // On every foreground: refill the window (time has moved on) and look for holiday updates,
        // which re-trigger the task above when they change the data.
        // Fixed-date rings are absolute instants: re-plan so 07:00 means 07:00 in the new zone.
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            replan()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            scheduler.refreshAuthorization()
            replan()
            Task { await holidays.refresh() }
        }
    }

    @ViewBuilder
    private func skipNextAction(for record: AlarmRecord, next: PlannedRing?) -> some View {
        if record.isEnabled && !record.core.isOneTime {
            Button("Skip next", systemImage: "bell.slash") {
                guard let next,
                      nextRingingOccurrence(
                          for: record.core, calendars: holidays.calendars, now: .now, calendar: .current
                      )?.localDate == next.localDate
                else { return }
                record.daysOff.insert(next.localDate)
            }
            .disabled(next == nil)
        }
    }

    private func replan() {
        scheduler.replan(records.retiringSpentOneTimes(), calendars: holidays.calendars)
    }

    /// Calendar-years with no holiday data that an enabled Alarm will ring through.
    private var uncoveredYears: [CalendarYear] {
        let plan = planRings(alarms: records.map(\.core), calendars: holidays.calendars, now: .now, calendar: .current)
        let calendarOf = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0.calendarID) })
        let years = plan.compactMap { ring -> CalendarYear? in
            guard ring.decision == .ringUncovered, let id = calendarOf[ring.alarmID] else { return nil }
            return CalendarYear(calendar: id, year: ring.localDate.year)
        }
        return Array(Set(years)).sorted { ($0.year, $0.calendar.rawValue) < ($1.year, $1.calendar.rawValue) }
    }
}

private struct CalendarYear: Hashable {
    let calendar: HolidayCalendarID
    let year: Int
}

private struct PlanInput: Equatable {
    let alarms: [DailyAlarmCore.Alarm]
    let calendars: [HolidayCalendar]
}

private struct AlarmRow: View {
    @Bindable var record: AlarmRecord
    let next: PlannedRing?

    var body: some View {
        let exceptions = record.core.weekdayExceptions.sorted { $0.key < $1.key }
        let names = Calendar.current.shortWeekdaySymbols
        Toggle(isOn: Binding(
            get: { record.isEnabled },
            set: { on in
                record.isEnabled = on
                if on { record.pinOneTime() }
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "%02d:%02d", record.hour, record.minute))
                    .font(.largeTitle.monospacedDigit())
                Text([record.label, repeatSummary(record.repeatDays), String(localized: record.calendarID.displayName)]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !exceptions.isEmpty {
                    Text(exceptions.map { day, time in
                        "\(names[day.rawValue - 1]) \(String(format: "%02d:%02d", time.hour, time.minute))"
                    }.joined(separator: " · "))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
                if let next {
                    Text("Next: \(next.date.formatted(.dateTime.weekday(.abbreviated).day().month()))")
                        .font(.footnote)
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
    }
}

func repeatSummary(_ days: Set<Weekday>) -> String {
    if days.isEmpty { return String(localized: "Once") }
    let symbols = Calendar.current.shortWeekdaySymbols
    return days.sorted().map { symbols[$0.rawValue - 1] }.joined(separator: " ")
}
