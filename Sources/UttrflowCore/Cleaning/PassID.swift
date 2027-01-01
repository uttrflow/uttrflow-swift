/// Names one cleaning pass, so a word can say which pass removed or rewrote it.
public struct PassID: Hashable, Sendable, RawRepresentable, Codable, ExpressibleByStringLiteral,
    CustomStringConvertible
{
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }

    public var description: String { rawValue }
}

extension PassID {
    /// Um, uh, hmm and the rest of what was never meant as words.
    public static let fillers: PassID = "fillers"
    /// The same short word said twice in a row.
    public static let stammers: PassID = "stammers"
    /// A run of two to four words said twice in a row.
    public static let repeatedPhrase: PassID = "repeatedPhrase"
    /// The half of a sentence the speaker took back.
    public static let selfCorrection: PassID = "selfCorrection"
    /// "Comma", "full stop" and their kind, spoken as instructions.
    public static let spokenPunctuation: PassID = "spokenPunctuation"
    /// An emoji said by name, such as "thumbs up emoji".
    public static let spokenEmoji: PassID = "spokenEmoji"
    /// Spoken casing commands: an identifier style in code, capitals for a word or a span in prose.
    public static let spokenCasing: PassID = "spokenCasing"
    /// A spoken spreadsheet formula, written as the formula.
    package static let formulaNotation: PassID = "formulaNotation"
    /// Spoken symbol commands in code editors.
    public static let codeEditorCommands: PassID = "codeEditorCommands"
    /// "New line", "new paragraph", "bullet point", spoken as instructions.
    public static let layoutWords: PassID = "layoutWords"
    /// "Next item", "new item" and "new heading", written as the next mark of the Markdown already there.
    package static let markdownContinuation: PassID = "markdownContinuation"
    /// Spoken numbers written as numerals.
    public static let numberForms: PassID = "numberForms"
    /// The apostrophe a contraction was said without.
    public static let contractions: PassID = "contractions"
    /// Spaces around the marks the other passes put in.
    public static let spacing: PassID = "spacing"
    /// The full stop between two clauses, or the comma after a head such as "sorry", put where the speaker paused.
    package static let pauseStop: PassID = "pauseStop"
    public static let spelledInitialism: PassID = "spelledInitialism"
    /// An acronym said as one word, written in its known casing.
    public static let acronymCasing: PassID = "acronymCasing"
    /// "at Sam" opening a chat message or clause, written as the mention "@Sam".
    public static let atMention: PassID = "atMention"
    /// A word replaced by one said the same, which the local model found far likelier in its sentence.
    package static let soundAlikes: PassID = "soundAlikes"
    /// The case of the first word, which the formatter decides.
    public static let firstWord: PassID = "firstWord"
    /// The last mark, which the formatter decides.
    public static let terminalStop: PassID = "terminalStop"
    /// The words a model repeated back from the text before the caret.
    public static let caretEcho: PassID = "caretEcho"
}
