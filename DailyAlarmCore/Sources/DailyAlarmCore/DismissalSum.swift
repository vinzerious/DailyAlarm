public struct DismissalSum: Equatable, Sendable {
    public let left: Int
    public let right: Int

    public init(draw: (ClosedRange<Int>) -> Int = { Int.random(in: $0) }, excluding previous: Self? = nil) {
        left = draw(10...99)
        let candidate = draw(10...99)
        right = previous?.left == left && previous?.right == candidate ? (candidate == 99 ? 10 : candidate + 1) : candidate
    }

    public func accepts(_ input: String) -> Bool { Int(input) == left + right }
}
