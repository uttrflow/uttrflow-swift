/// How long the person pauses while speaking, which sets how long a pause must be before a sentence ends.
public enum PauseLength: String, Sendable, Equatable, Codable, CaseIterable {
    /// The shipped threshold.
    case usual
    /// A threshold two and a half times as long, above a 1.5 s pause left mid-sentence.
    case long
    /// As long as the recogniser's window, so no pause ends a sentence.
    case veryLong

    /// The silence that ends a sentence, in seconds.
    public var sentencePause: Double {
        switch self {
        case .usual: 0.8
        case .long: 2
        case .veryLong: 30
        }
    }
}
