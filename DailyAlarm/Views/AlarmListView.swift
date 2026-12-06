import DailyAlarmCore
import SwiftData
import SwiftUI

struct AlarmListView: View {
    @Environment(\.modelContext) private var context
    @Environment(RingScheduler.self) private var scheduler
    @Environment(HolidayStore.self) private var holidays
    @Query(sort: [SortDescriptor(\AlarmRecord.hour), SortDescriptor(\AlarmRecord.minute)])
    private var records: [AlarmRecord]

    @State private var editing: AlarmRecord?
    @State private var isAdding = false

    var body: some View {
        NavigationStack {
            List {
                if let error = scheduler.lastError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                }
                ForEach(records) { record in
                    NavigationLink(value: record) {
                        AlarmRow(record: record)
                    }
                    .swipeActions(edge: .leading) {
                        Button("Edit") { editing = record }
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
        // Re-plan on launch and whenever any Alarm or the holiday data changes.
        .task(id: PlanInput(alarms: records.map(\.core), calendars: holidays.calendars)) {
            scheduler.replan(records.map(\.core), calendars: holidays.calendars)
        }
    }
}

private struct PlanInput: Equatable {
    let alarms: [DailyAlarmCore.Alarm]
    let calendars: [HolidayCalendar]
}

private struct AlarmRow: View {
    @Bindable var record: AlarmRecord

    var body: some View {
        Toggle(isOn: $record.isEnabled) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "%02d:%02d", record.hour, record.minute))
                    .font(.largeTitle.monospacedDigit())
                Text([record.label, repeatSummary(record.repeatDays), String(localized: record.calendarID.displayName)]
                    .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

func repeatSummary(_ days: Set<Weekday>) -> String {
    let symbols = Calendar.current.shortWeekdaySymbols
    return days.sorted().map { symbols[$0.rawValue - 1] }.joined(separator: " ")
}
