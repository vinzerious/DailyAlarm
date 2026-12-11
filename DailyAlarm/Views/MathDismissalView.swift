import DailyAlarmCore
import SwiftUI

struct MathDismissalView: View {
    @Environment(RingScheduler.self) private var scheduler
    let ring: MathDismissalRing
    @State private var sum = DismissalSum()
    @State private var answer = ""
    @State private var incorrect = false
    @State private var busy = false
    @State private var failure: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(ring.title)
                    Text("\(sum.left) + \(sum.right)")
                        .font(.largeTitle.monospacedDigit())
                    TextField("Answer", text: $answer)
                        .keyboardType(.numberPad)
                        .focused($focused)
                    if incorrect { Text("Try another sum.").foregroundStyle(.secondary) }
                    if let failure { Text(failure).foregroundStyle(.red) }
                }
                Button("Submit", action: submit).disabled(busy || answer.isEmpty)
                Button("Snooze") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            try await scheduler.snooze(
                                systemID: ring.id, alarmID: ring.alarmID, title: ring.title, requiresMath: true
                            )
                            scheduler.closeMathDismissal()
                        } catch {
                            failure = error.localizedDescription
                        }
                    }
                }
                .disabled(busy)
            }
            .navigationTitle("Solve a sum to stop")
            .task { focused = true }
            .task { await scheduler.observeMathDismissal(ring) }
        }
    }

    private func submit() {
        guard sum.accepts(answer) else {
            sum = DismissalSum(excluding: sum)
            answer = ""
            incorrect = true
            return
        }
        do { try scheduler.stopMathDismissal(ring) }
        catch { failure = error.localizedDescription }
    }
}
