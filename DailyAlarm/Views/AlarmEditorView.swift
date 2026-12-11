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
    @State private var calendarID: HolidayCalendarID
    @State private var rotates: Bool
    @State private var rotationDaysOn: Int
    @State private var rotationDaysOff: Int
    @State private var rotationStart: Date
    @State private var usesWeekdayTimes: Bool
    @State private var weekdayTimes: [Weekday: AlarmTime]

    init(record: AlarmRecord?) {
        self.record = record
        let hour = record?.hour ?? 7
        let minute = record?.minute ?? 0
        _time = State(initialValue: Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now)
        _repeatDays = State(initialValue: record?.repeatDays ?? Weekday.workdays)
        let rotation = record?.rotation
        _rotates = State(initialValue: rotation != nil)
        _rotationDaysOn = State(initialValue: rotation?.daysOn ?? 4)
        _rotationDaysOff = State(initialValue: rotation?.daysOff ?? 2)
        _rotationStart = State(initialValue: rotation?.firstDay.startOfDay(in: .current) ?? .now)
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
                    Picker("Repeat", selection: $rotates) {
                        Text("Weekdays").tag(false)
                        Text("Rotation").tag(true)
                    }
                    if rotates {
                        Stepper("Days on: \(rotationDaysOn)", value: $rotationDaysOn, in: 1...14)
                        Stepper("Days off: \(rotationDaysOff)", value: $rotationDaysOff, in: 1...14)
                        DatePicker("First day on", selection: $rotationStart, displayedComponents: .date)
                    } else {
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
                }

                if !rotates && !repeatDays.isEmpty {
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
        target.rotation = rotates ? ShiftRotation(
            daysOn: rotationDaysOn, daysOff: rotationDaysOff, firstDay: LocalDate(rotationStart, in: .current)
        ) : nil
        target.weekdayTimes = !rotates && usesWeekdayTimes ? weekdayTimes : [:]
        target.calendarID = calendarID
        target.label = label.trimmingCharacters(in: .whitespaces)
        target.pinOneTime()
        if record == nil { context.insert(target) }
        dismiss()
    }
}
