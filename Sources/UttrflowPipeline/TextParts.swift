// Splits a whole dictation into parts the tidier can hold, by its words and never by its pauses. See `Docs/cleanup-design.md` §7.
import UttrflowAI
import UttrflowCore

/// Where a text is cut so each part is tidied whole.
package struct TextParts: Sendable, Equatable {
    /// The most words one part holds; a longer request loses words and outlasts its time. See `Docs/context-budget.md`.
    static let longest = 150

    /// The fewest words a part before the last holds; much shorter parts cut inside a spoken list. See `Docs/cleanup-design.md` §7.
    let shortest: Int
    /// The fewest words a cut leaves after it, so no part is a stray phrase.
    let remainder: Int
    /// The most words a text holds before it is cut at all.
    let uncut: Int

    /// The parts a dictation is tidied in.
    package static let standard = TextParts(shortest: longest * 2 / 3, remainder: 25, uncut: longest)

    /// Parts small enough to be finished while the key is held.
    package static let spoken = sentences(ofAtLeast: 25)

    /// Parts that end at the first sentence end past `shortest` words, however short the text is.
    package static func sentences(ofAtLeast shortest: Int) -> TextParts {
        TextParts(shortest: shortest, remainder: 1, uncut: shortest)
    }

    /// The word ranges of the parts, in order and covering every word: each ends at a sentence end, else a clause end.
    func ranges(of words: [String]) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = 0
        while words.count - start > uncut {
            let openings = openings(in: words, from: start)
            let sentenceEnd = sentenceEnd(in: words, among: openings)
            guard sentenceEnd != nil || words.count - start > Self.longest else { break }
            let end =
                sentenceEnd
                ?? openings.first { WordShape(words[$0 - 1]).endsClause }
                ?? openings.first { Self.opensClause(words, at: $0) }
                ?? openings.upperBound
            ranges.append(start..<end)
            start = end
        }
        if start < words.count { ranges.append(start..<words.count) }
        return ranges
    }

    /// Whether these words are tidied in more than one part.
    package func isCut(_ words: [String]) -> Bool { ranges(of: words).count > 1 }

    /// The parts a text still being spoken has finished: those ``ranges(of:)`` already cuts at a sentence end, which it keeps however long the text grows.
    func finished(in words: [String]) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = 0
        while words.count - start > uncut,
            let end = sentenceEnd(in: words, among: openings(in: words, from: start))
        {
            ranges.append(start..<end)
            start = end
        }
        return ranges
    }

    /// The words the part after the one beginning at `start` may open with.
    private func openings(in words: [String], from start: Int) -> ClosedRange<Int> {
        (start + shortest)...min(start + Self.longest, words.count - remainder)
    }

    /// The first sentence end, because the words after it cannot change which one is first.
    private func sentenceEnd(in words: [String], among openings: ClosedRange<Int>) -> Int? {
        openings.first { Self.endsSentence(words, before: $0) }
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
                text: text, start: words.first?.start ?? .zero, end: words.last?.end ?? .zero, words: timed)
            return Transcription(
                text: text, detectedLanguage: detectedLanguage, segments: scored ? [segment] : [],
                audioDuration: max(.zero, segment.end - segment.start))
        }
    }
}
