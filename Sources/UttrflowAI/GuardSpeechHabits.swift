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
                let followsAuxiliary =
                    FunctionWords.auxiliaries.contains(previous) || ["it's", "its"].contains(previous)
                // "is like 12" is an approximation, so a number keeps its "like".
                if followsAuxiliary, !FunctionWords.determiners.contains(next), !NumberWords.isNumber(next),
                    !next.contains(where: \.isNumber)
                {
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
                // "my manager he told me": a possessed noun names the subject; "the person he likes" may not.
                if index > 1, index + 1 < words.count, tags[index - 1] == .noun, tags[index + 1] == .verb,
                    FunctionWords.possessives.contains(words[index - 2]),
                    !isRelativeSubject(before: index + 2, in: tokens, tags: tags)
                {
                    habits.insert(index)
                }
            default: break
            }
        }
        return habits
    }

    /// Whether a second verb follows with no subject of its own, as in "the person he likes is here".
    private static func isRelativeSubject(
        before start: Int, in tokens: [GrammarToken], tags: [NLTag?]
    ) -> Bool {
        for index in start..<tokens.count {
            if tokens[index].startsSentence { return false }
            let word = tokens[index].lookup
            if FunctionWords.determiners.contains(word)
                || FunctionWords.subjectPronouns.contains(word)
            {
                return false
            }
            if FunctionWords.auxiliaries.contains(word) || tags[index] == .verb { return true }
        }
        return false
    }

    /// Rewritten words a split sentence needs and the speech lacks: an "it" heading a new sentence before its verb.
    static func restoredSubjects(in alignment: RewriteAlignment) -> Set<Int> {
        let written = alignment.rewritten
        let heard = LexicalClass.tags(ofWords: alignment.kept.map(\.lookup))
        return Set(
            written.indices.dropLast().filter { index in
                guard index > 0, written[index].startsSentence, written[index].lookup == "it",
                    FunctionWords.modals.contains(written[index + 1].lookup),
                    let change = alignment.changes.first(where: {
                        $0.rewritten.contains(index) && $0.kept.isEmpty
                    }),
                    change.kept.lowerBound > 0
                else { return false }
                // Only a clause already complete, "very simple should", lacks a subject for the modal.
                let end = change.kept.lowerBound
                return heard[end - 1] == .adjective
                    && !(1..<end).contains { relates(at: $0, in: alignment.kept, tagged: heard) }
            })
    }

    /// Whether the word opens a relative clause: "who" or "which", or "that" straight after what it describes.
    private static func relates(at index: Int, in words: [GrammarToken], tagged tags: [NLTag?]) -> Bool {
        let word = words[index].lookup
        return word == "who" || word == "which"
            || word == "that" && (tags[index - 1] == .noun || tags[index - 1] == .pronoun)
    }

    /// Whether the words hold Hindi written in Latin letters, whose grammar is never corrected as English.
    static func hasRomanisedHindiWords(_ words: [String]) -> Bool {
        words.contains { word in
            !(FunctionWords.holds(word) && !HindiWords.functionWords.contains(word))
                && !LexicalClass.isKnownEnglishWord(word)
                && (HindiWords.negations.contains(word) || WordForms.hindiVerbStems.contains(word)
                    || WordForms.hindiVerbForms.contains(word) || !HindiWords.classes(of: word).isEmpty)
        }
    }
}
