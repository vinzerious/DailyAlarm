import DailyAlarmCore
import SwiftData
import SwiftUI

/// Creates a new Alarm (`record == nil`) or edits an existing one.
struct AlarmEditorView: View {
    let record: AlarmRecord?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var time: Date
    @State private var repeatDays: Set<Weekday>
    @State private var label: String
    @State private var snoozeLimit: SnoozeLimit
    @State private var calendarID: HolidayCalendarID
    @State private var usesWeekdayTimes: Bool
    @State private var weekdayTimes: [Weekday: AlarmTime]

    init(record: AlarmRecord?) {
        self.record = record
        let hour = record?.hour ?? 7
        let minute = record?.minute ?? 0
        _time = State(initialValue: Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now)
        _snoozeLimit = State(initialValue: record?.snoozeLimit ?? .unlimited)
        _repeatDays = State(initialValue: record?.repeatDays ?? Weekday.workdays)
        let exceptions = record?.core.weekdayExceptions ?? [:]
        _weekdayTimes = State(initialValue: exceptions)
        _usesWeekdayTimes = State(initialValue: !exceptions.isEmpty)
        _label = State(initialValue: record?.label ?? "")
        _calendarID = State(initialValue: record?.calendarID ?? .thaiGovernment)
    }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)

                Section("Repeat") {
                    ForEach(Weekday.allCases, id: \.self) { day in
                        Toggle(Calendar.current.weekdaySymbols[day.rawValue - 1], isOn: Binding(
                            get: { repeatDays.contains(day) },
                            set: { on in
                                if on {
                                    repeatDays.insert(day)
                                } else {
                                    repeatDays.remove(day)
                                    weekdayTimes.removeValue(forKey: day)
                                    if repeatDays.isEmpty { usesWeekdayTimes = false }
                                }
                            }
                        ))
                    }
                }

                if !repeatDays.isEmpty {
                    Section {
                        Toggle("Different time on some days", isOn: $usesWeekdayTimes)
                            .onChange(of: usesWeekdayTimes) { _, on in
                                if !on { weekdayTimes.removeAll() }
                            }
                        if usesWeekdayTimes {
                            ForEach(repeatDays.sorted(), id: \.self) { day in
                                DatePicker(
                                    Calendar.current.weekdaySymbols[day.rawValue - 1],
                                    selection: weekdayTimeBinding(for: day),
                                    displayedComponents: .hourAndMinute
                                )
                            }
                        }
                    }
                }

                Section {
                    Picker("Skip holidays of", selection: $calendarID) {
                        ForEach(HolidayCalendarID.allCases, id: \.self) { id in
                            Text(id.displayName).tag(id)
                        }
                    }
                } footer: {
                    Text("The alarm stays silent on this calendar's holidays.")
                }

                Section {
                    TextField("Label", text: $label)
                    Picker("Snooze", selection: $snoozeLimit) {
                        ForEach(SnoozeLimit.allCases, id: \.self) { limit in
                            switch limit {
                            case .unlimited: Text("Unlimited").tag(limit)
                            case .none: Text("No snooze").tag(limit)
                            default: Text(limit.rawValue, format: .number).tag(limit)
                            }
                        }
                    }
                }

                if let record {
                    Section {
                        Button("Delete Alarm", role: .destructive) {
                            context.delete(record)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(record == nil ? "Add Alarm" : "Edit Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
    }

    private func weekdayTimeBinding(for day: Weekday) -> Binding<Date> {
        Binding(
            get: {
                guard let exception = weekdayTimes[day] else { return time }
                return Calendar.current.date(
                    bySettingHour: exception.hour, minute: exception.minute, second: 0, of: time
                ) ?? time
            },
            set: { value in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
                if let hour = parts.hour, let minute = parts.minute {
                    weekdayTimes[day] = AlarmTime(hour: hour, minute: minute)
                }
            }
        )
    }

    private func save() {
        let target = record ?? AlarmRecord()
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        target.hour = parts.hour ?? 7
        target.minute = parts.minute ?? 0
        target.repeatDays = repeatDays
        target.weekdayTimes = usesWeekdayTimes ? weekdayTimes : [:]
        target.calendarID = calendarID
        target.snoozeLimit = snoozeLimit
        target.label = label.trimmingCharacters(in: .whitespaces)
        target.pinOneTime()
        if record == nil { context.insert(target) }
        dismiss()
    }
}
