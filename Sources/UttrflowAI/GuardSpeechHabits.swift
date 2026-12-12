import NaturalLanguage
import UttrflowCore

// Spoken habits a correction may leave out: each needs its grammatical position, never the word alone.
extension MeaningPreservationGuard {
    /// Kept words a correction may drop: a filler "like", a hedging "kind of" and a subject said twice.
    static func spokenHabits(in tokens: [GrammarToken]) -> Set<Int> {
        let words = tokens.map(\.lookup)
        let tags = LexicalClass.tags(ofWords: words)
        var habits: Set<Int> = []
        for index in words.indices {
            let previous = index > 0 ? words[index - 1] : ""
            let next = index + 1 < words.count ? words[index + 1] : ""
            switch words[index] {
            case "like" where tags[index] != .verb:
                // "is like very bad", never "looks like rain" or "is like a dream".
                if fillerLikeAfter.contains(previous), !FunctionWords.determiners.contains(next) {
                    habits.insert(index)
                }
            case "kind", "sort":
                // "to kind of handle it", never "a kind of tree".
                if next == "of", index + 2 < words.count, !FunctionWords.determiners.contains(previous),
                    tags[index + 2] == .verb || tags[index + 2] == .adjective || tags[index + 2] == .adverb
                {
                    habits.formUnion([index, index + 1])
                }
            case "he", "she", "it", "they":
                // "my manager he told me": a determined noun already names the subject.
                if index > 1, index + 1 < words.count, tags[index - 1] == .noun, tags[index + 1] == .verb,
                    FunctionWords.determiners.contains(words[index - 2])
                {
                    habits.insert(index)
                }
            default: break
            }
        }
        return habits
    }

    /// Rewritten words a split sentence owes and the speaker left out: an "it" heading a new sentence before its verb.
    static func restoredSubjects(in alignment: RewriteAlignment) -> Set<Int> {
        let written = alignment.rewritten
        return Set(
            written.indices.dropLast().filter { index in
                index > 0 && written[index].startsSentence && written[index].lookup == "it"
                    && FunctionWords.auxiliaries.contains(written[index + 1].lookup)
                    && alignment.changes.contains { $0.rewritten.contains(index) && $0.kept.isEmpty }
            })
    }

    /// The words a filler "like" follows.
    private static let fillerLikeAfter: Set<String> = [
        "is", "are", "was", "were", "be", "been", "has", "have", "had", "it's", "its",
    ]

    /// Whether the words hold Hindi written in Latin letters, whose grammar is never corrected as English.
    static func hasRomanisedHindiWords(_ words: [String]) -> Bool {
        words.contains { word in
            !FunctionWords.holds(word) && !LexicalClass.isKnownEnglishWord(word)
                && (HindiWords.negations.contains(word) || WordForms.hindiVerbStems.contains(word)
                    || WordForms.hindiVerbForms.contains(word) || !HindiWords.classes(of: word).isEmpty)
        }
    }
}
