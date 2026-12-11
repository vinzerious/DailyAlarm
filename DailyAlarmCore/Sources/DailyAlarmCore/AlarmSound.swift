public enum AlarmSound: String, CaseIterable, Codable, Sendable {
    case classic, chime
    case softBells = "soft-bells"
    case digital, rising

    public init(storedValue: String?) {
        self = storedValue.flatMap(Self.init(rawValue:)) ?? .classic
    }

    public var filename: String { rawValue + ".wav" }
}
