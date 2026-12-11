import DailyAlarmCore
import SwiftUI

/// Upcoming Occurrences of one Alarm with Skip reasons, Override and Day Off toggles.
struct UpcomingView: View {
    @Bindable var record: AlarmRecord
    @Environment(HolidayStore.self) private var holidays
    @State private var isEditing = false

    var body: some View {
        List {
            if !record.isEnabled {
                Label("This alarm is off. Nothing will ring.", systemImage: "bell.slash")
                    .foregroundStyle(.secondary)
            }
            ForEach(occurrences, id: \.localDate) { ring in
                OccurrenceRow(record: record, ring: ring, holiday: holiday(on: ring.localDate))
            }
        }
        .navigationTitle(String(format: "%02d:%02d", record.hour, record.minute))
        .toolbar {
            Button("Edit") { isEditing = true }
        }
        .sheet(isPresented: $isEditing) { AlarmEditorView(record: record) }
    }

    /// Planned as if enabled, so the user can prepare Overrides and Days Off before turning it on.
    private var occurrences: [PlannedRing] {
        var alarm = record.core
        alarm.isEnabled = true
        return planRings(alarms: [alarm], calendars: holidays.calendars, now: .now, calendar: .current)
    }

    private func holiday(on date: LocalDate) -> Holiday? {
        holidays.calendars.first { $0.id == record.calendarID }?.holiday(on: date)
    }
}

private struct OccurrenceRow: View {
    @Bindable var record: AlarmRecord
    let ring: PlannedRing
    let holiday: Holiday?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(ring.date, format: .dateTime.weekday(.wide).day().month().hour().minute())
                Spacer()
                Image(systemName: ring.decision.rings ? "bell.fill" : "bell.slash")
                    .foregroundStyle(ring.decision.rings ? Color.accentColor : .secondary)
                    .accessibilityLabel(ring.decision.rings ? Text("Rings") : Text("Silent"))
            }
            if record.repeatDays.isEmpty {
                // One-time Alarm: Holidays don't apply.
                Toggle("Day Off", isOn: membership(\.daysOff))
            } else if ring.decision == .ringUncovered {
                Text("No holiday data for this year yet. Rings normally.")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
                Toggle("Day Off", isOn: membership(\.daysOff))
            } else if let holiday {
                Text(holiday.localizedName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Toggle("Ring anyway", isOn: membership(\.overrides))
                if ring.decision == .skipDayOff {
                    Toggle("Day Off", isOn: membership(\.daysOff))
                }
            } else {
                Toggle("Day Off", isOn: membership(\.daysOff))
            }
        }
    }

    private func membership(_ keyPath: ReferenceWritableKeyPath<AlarmRecord, Set<LocalDate>>) -> Binding<Bool> {
        Binding(
            get: { record[keyPath: keyPath].contains(ring.localDate) },
            set: { on in
                if on { record[keyPath: keyPath].insert(ring.localDate) } else { record[keyPath: keyPath].remove(ring.localDate) }
            }
        )
    }
}
