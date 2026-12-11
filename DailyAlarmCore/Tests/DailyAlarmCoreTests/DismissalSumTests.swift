import DailyAlarmCore
import Testing

@Test func dismissalSumUsesTwoDigitOperandsAndRequiresTheCorrectAnswer() {
    var draws = [10, 99]
    let sum = DismissalSum { range in
        #expect(range == 10...99)
        return draws.removeFirst()
    }
    #expect(sum.accepts("109"))
    #expect(!sum.accepts("108"))
    #expect(!sum.accepts("109x"))
    let previous = DismissalSum(draw: { _ in 99 })
    #expect(DismissalSum(draw: { _ in 99 }, excluding: previous) != previous)
}
