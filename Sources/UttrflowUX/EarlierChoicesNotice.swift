// The one-time notice for a person whose earlier privacy choices have no control. See `Design/released/privacy-choices-notice.html`.
import UttrflowPredict
public import UttrflowSettings

/// What the notice says; it names only the choices this person made.
public struct EarlierChoicesNotice: Sendable, Equatable {
    public let title: String
    public let message: String
    /// One line per choice, in the words its setting used.
    public let choices: [String]
    public let closing: String
    /// The button that keeps every dictation until it is deleted by hand.
    public let keepTitle: String
    /// The button that turns on deletion after seven days.
    public let deleteTitle: String

    /// The notice for these settings, or `nil` when nothing is waiting for an answer.
    public init?(for settings: Settings) {
        let earlier = settings.earlierChoices
        guard !earlier.isEmpty else { return nil }
        title = "Dictations are now kept on this Mac"
        message =
            "Uttrflow now keeps every dictation until you delete it, and learns your words in every app. "
            + "It also reads the text around your cursor in every app. "
            + (earlier.count == 1
                ? "This choice of yours no longer exists:" : "These choices of yours no longer exist:")
        choices = earlier.map(Self.line)
        closing =
            "None of this leaves your Mac, and password fields are never read. Deleting after 7 days "
            + "removes the text; words it learned stay. You can change this in Settings \u{203A} Privacy."
        keepTitle = "Keep dictations"
        deleteTitle = "Delete after 7 days"
    }

    /// One earlier choice as its setting worded it.
    private static func line(_ choice: Settings.EarlierChoice) -> String {
        switch choice {
        case .keepsNoTranscripts: "Keep no dictation text"
        case .leftOutOfHistory(let apps): "Left out of History: \(names(apps))"
        case .neverLearnsFrom(let apps): "Never learn from: \(names(apps))"
        case .nameOnly: "App name only"
        case .nameOnlyIn(let apps): "App name only: \(apps.map(\.title).joined(separator: ", "))"
        case .learnsNothing: "Learn from my dictation: off"
        case .retention(let days): "Keep dictations for: \(SettingsRetention.title(days: days))"
        }
    }

    private static func names(_ bundleIdentifiers: [String]) -> String {
        bundleIdentifiers.map { SuggestionApplications.name(of: $0) }.joined(separator: ", ")
    }
}
