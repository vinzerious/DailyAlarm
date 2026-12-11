import AVFAudio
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
    @State private var sound: AlarmSound
    @State private var preview: AVAudioPlayer?

    init(record: AlarmRecord?) {
        self.record = record
        let hour = record?.hour ?? 7
        let minute = record?.minute ?? 0
        _time = State(initialValue: Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now) ?? .now)
        _repeatDays = State(initialValue: record?.repeatDays ?? Weekday.workdays)
        _label = State(initialValue: record?.label ?? "")
        _calendarID = State(initialValue: record?.calendarID ?? .thaiGovernment)
        _sound = State(initialValue: record?.sound ?? .classic)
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
                            set: { on in if on { repeatDays.insert(day) } else { repeatDays.remove(day) } }
                        ))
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
                    Picker("Sound", selection: $sound) {
                        ForEach(AlarmSound.allCases, id: \.self) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .onChange(of: sound) { _, option in playPreview(option) }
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
            .onDisappear { preview?.stop() }
            .navigationTitle(record == nil ? "Add Alarm" : "Edit Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
    }

    private func playPreview(_ sound: AlarmSound) {
        preview?.stop()
        guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: "wav") else { return }
        preview = try? AVAudioPlayer(contentsOf: url)
        preview?.play()
    }

    private func save() {
        let target = record ?? AlarmRecord()
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        target.hour = parts.hour ?? 7
        target.minute = parts.minute ?? 0
        target.repeatDays = repeatDays
        target.calendarID = calendarID
        target.sound = sound
        target.label = label.trimmingCharacters(in: .whitespaces)
        target.pinOneTime()
        if record == nil { context.insert(target) }
        dismiss()
    }
}

private extension AlarmSound {
    var displayName: LocalizedStringResource {
        switch self {
        case .classic: "Classic"
        case .chime: "Chime"
        case .softBells: "Soft bells"
        case .digital: "Digital"
        case .rising: "Rising"
        }
    }
}
