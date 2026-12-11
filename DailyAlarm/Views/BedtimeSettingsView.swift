import SwiftUI

struct BedtimeSettingsView: View {
    @Environment(BedtimeNotifications.self) private var bedtime

    var body: some View {
        Form {
            Toggle("Bedtime reminder", isOn: Binding(get: { bedtime.enabled }, set: bedtime.setEnabled))
            if bedtime.enabled {
                Picker("Sleep length", selection: Binding(get: { bedtime.sleepMinutes }, set: bedtime.setSleepMinutes)) {
                    ForEach(BedtimeNotifications.sleepLengths, id: \.self) { minutes in
                        Text(Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes])))
                            .tag(minutes)
                    }
                }
                if bedtime.authorization == .denied {
                    Label("Bedtime notifications are off in Settings.", systemImage: "bell.slash")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Settings")
    }
}
