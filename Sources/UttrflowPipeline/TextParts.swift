// Splits a whole dictation into parts the tidier can hold, by its words and never by its pauses. See `Docs/cleanup-design.md` §7.
import UttrflowAI
import UttrflowCore

/// Where a long text is cut so each part is tidied whole.
enum TextParts {
    /// The most words one part holds; a longer request loses words and outlasts its time. See `Docs/context-budget.md`.
    static let longest = 150

    /// The word ranges of the parts, in order and covering every word: each ends at a sentence end, else a clause end.
    static func ranges(of words: [String]) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = 0
        while words.count - start > longest {
            let end = cut(words, from: start)
            ranges.append(start..<end)
            start = end
        }
        if start < words.count { ranges.append(start..<words.count) }
        return ranges
    }

    /// The word the next part opens with: the best boundary nearest to an even share of what is left.
    private static func cut(_ words: [String], from start: Int) -> Int {
        let left = words.count - start
        let share = left / ((left + longest - 1) / longest)
        // A part under half its share leaves the rest too long, so no boundary is taken from there.
        let openings = (start + max(1, share / 2))...(start + longest)
        let nearest = { (openings: [Int]) in
            openings.min { abs($0 - start - share) < abs($1 - start - share) }
        }
        return nearest(openings.filter { endsSentence(words, before: $0) })
            ?? nearest(openings.filter { WordShape(words[$0 - 1]).endsClause })
            ?? nearest(openings.filter { opensClause(words, at: $0) })
            ?? start + share
    }

    private static func endsSentence(_ words: [String], before opening: Int) -> Bool {
        Abbreviations.endsSentence(words[opening - 1], followedBy: words[opening])
    }

    /// Whether the word joins a clause to the one before it, "and we" or "because it", where speech with no marks is cut.
    private static func opensClause(_ words: [String], at opening: Int) -> Bool {
        guard opening + 1 < words.count else { return false }
        let key = WordShape(words[opening]).key
        return (FunctionWords.isCoordinator(key) || key == "because")
            && QuestionShape.subjects.contains(WordShape(words[opening + 1]).key)
    }
}

extension Transcription {
    /// The speech cut at `ranges` of its words, each part keeping the scores and times of the words in it.
    func parts(_ ranges: [Range<Int>]) -> [Transcription] {
        guard ranges.count > 1 else { return [self] }
        let draft = Draft(transcription: self)
        let scored =
            segments.contains { !$0.words.isEmpty }
            && EvidencePolicy.unscored(draft, in: .dictionarySpellings) == nil
        return ranges.map { range in
            let words = draft.words[range]
            let text = words.map(\.text).joined(separator: " ")
            let timed = words.map {
                TranscribedWord(
                    text: $0.text, confidence: $0.confidence, settled: $0.settled, start: $0.start,
                    end: $0.end)
            }
            let segment = TranscriptionSegment(
                text: text, start: words.first?.start ?? .zero, end: words.last?.end ?? audioDuration,
                words: timed)
            return Transcription(
                text: text, detectedLanguage: detectedLanguage, segments: scored ? [segment] : [],
                audioDuration: audioDuration)
        }
    }
}
