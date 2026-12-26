// The five measures of one long dictation's final text against the text the speaker meant. See `Docs/measuring-accuracy.md`.
import UttrflowCore

/// The counts behind the five measures, kept as counts so dictations add up without averaging rates.
package struct FinalTextTally: Sendable, Equatable, Codable {
    package var referenceWords = 0
    /// Substitutions, deletions and insertions under the standard normalisation.
    package var wordErrors = 0
    /// Times a technical term stands in the reference.
    package var terms = 0
    /// The ones the output lacks or spells another way.
    package var wrongTerms = 0
    /// Output words that are neither in the sentence they land in, nor another form of a word in it, nor one split or joined.
    package var strangeWords = 0
    /// Output words closing a sentence where the reference runs on.
    package var falseStops = 0
    package var sentences = 0
    /// Reference sentences written with the same words, capitals and final mark.
    package var cleanSentences = 0

    package init() {}

    package var wordErrorRate: Double { Self.share(wordErrors, of: referenceWords) }
    package var wrongTermShare: Double { Self.share(wrongTerms, of: terms) }
    package var strangeWordsPerHundred: Double { Self.share(strangeWords, of: referenceWords) * 100 }
    package var falseStopsPerHundred: Double { Self.share(falseStops, of: referenceWords) * 100 }
    package var cleanSentenceShare: Double { Self.share(cleanSentences, of: sentences) }

    /// Each measure as a count of faults, in the order the report prints them.
    var faults: [(name: String, count: Int)] {
        [
            ("word errors", wordErrors), ("wrong terms", wrongTerms),
            ("words that do not belong", strangeWords), ("false stops", falseStops),
            ("sentences needing an edit", sentences - cleanSentences),
        ]
    }

    /// Whether the two were counted over the same reference text.
    func sameReference(as other: Self) -> Bool {
        referenceWords == other.referenceWords && terms == other.terms && sentences == other.sentences
    }

    package static func + (left: Self, right: Self) -> Self {
        var sum = left
        sum.referenceWords += right.referenceWords
        sum.wordErrors += right.wordErrors
        sum.terms += right.terms
        sum.wrongTerms += right.wrongTerms
        sum.strangeWords += right.strangeWords
        sum.falseStops += right.falseStops
        sum.sentences += right.sentences
        sum.cleanSentences += right.cleanSentences
        return sum
    }

    private static func share(_ count: Int, of whole: Int) -> Double {
        whole > 0 ? Double(count) / Double(whole) : 0
    }
}

/// One dictation's final text scored against its reference, with the faults named so a count can be checked by eye.
package struct FinalTextScore: Sendable, Equatable {
    /// Whether two words are one word in two forms, handed in because the word forms live with the clean-up rules.
    package typealias SameForm = @Sendable (String, String) -> Bool

    package let tally: FinalTextTally
    /// The wrong terms, as the reference writes them.
    package let wrongTerms: [String]
    /// The output words that do not belong, as written.
    package let strangeWords: [String]
    /// The output words that close a sentence too early.
    package let falseStops: [String]

    package static func measure(
        _ output: String, against reference: String, terms: [String],
        sameForm: SameForm = { _, _ in false }
    ) -> FinalTextScore {
        let aligned = AlignedText(reference: SeamScore.words(reference), written: SeamScore.words(output))
        let edits = WordErrorRate.measure(
            reference: TextNormaliser.standard.words(reference),
            hypothesis: TextNormaliser.standard.words(output))
        let places = terms.flatMap(aligned.places)
        let wrong = places.filter { !aligned.isWritten($0.range, exactly: $0.exactly) }
        let strange = aligned.strangeWords(sameForm: sameForm)
        let stops = aligned.falseStops
        var tally = FinalTextTally()
        tally.referenceWords = edits.referenceWordCount
        tally.wordErrors = edits.errors
        tally.terms = places.count
        tally.wrongTerms = wrong.count
        tally.strangeWords = strange.count
        tally.falseStops = stops.count
        tally.sentences = aligned.sentences.count
        tally.cleanSentences = aligned.cleanSentences
        return FinalTextScore(
            tally: tally,
            wrongTerms: wrong.map { place in
                AlignedText.trimmed(aligned.reference[place.range].map(\.surface).joined(separator: " "))
            },
            strangeWords: strange, falseStops: stops)
    }
}
