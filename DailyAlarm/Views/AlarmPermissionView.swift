import SwiftUI

/// Explains why DailyAlarm needs alarm permission before the system asks for it.
struct AlarmPermissionView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "alarm.fill")
                .font(.system(size: 64))
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text("Allow Alarms")
                .font(.largeTitle.bold())
            Text("DailyAlarm needs permission to schedule alarms so they ring on your work days, even in Silent mode or Focus, and stay quiet on the holidays you choose.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Spacer()
            Button(action: onContinue) {
                Text("Continue").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding()
        .interactiveDismissDisabled()
    }
}
