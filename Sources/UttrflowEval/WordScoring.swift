// Word error rate over plain words, for probes that score a transcript against what was said.
public import UttrflowCore

/// The words of a transcript as they are scored: lower case, letters and digits only.
public enum WordScoring {
    /// A word as compared against a reference: lower case, letters and digits only.
    public static func normalized(_ word: String) -> String {
        String(word.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// The words of `text` that score, empty words dropped.
    public static func scoredWords(_ text: String) -> [String] {
        WordTokens.words(text, .display).map(normalized).filter { !$0.isEmpty }
    }

    /// The word error rate of `hypothesis` against `reference`, both normalized.
    public static func wordErrorRate(hypothesis: String, reference: String) -> WordErrorRate {
        WordErrorRate.measure(reference: scoredWords(reference), hypothesis: scoredWords(hypothesis))
    }
}
