// Finds where the speaker paused in the tidied text, so a pause can still lay out a list or a paragraph. See `Docs/cleanup-design.md` §7.
import UttrflowAI
import UttrflowCore

/// The tidied text between two pauses, and the pause before it.
struct PausedText: Sendable, Equatable {
    let text: String
    let pause: Duration
}

/// The places in a dictation where the speaker paused, by the index of the spoken word each pause comes before.
struct PausedPlaces: Sendable {
    let pauses: [Int: Duration]

    /// Every joint between windows, and every gap between two timed words of at least `shortest`.
    init(in spoken: Transcription, joints: [Int: Duration], atLeast shortest: Duration) {
        let draft = Draft(transcription: spoken)
        var pauses: [Int: Duration] = [:]
        for index in draft.words.indices.dropFirst() {
            if let pause = draft.pause(before: index), pause >= shortest { pauses[index] = pause }
        }
        for (word, pause) in joints where word > 0 && word < draft.words.count {
            pauses[word] = max(pause, pauses[word] ?? .zero)
        }
        self.pauses = pauses
    }

    /// The tidied text of `words`, which begin at `start` in the dictation, cut before each word a pause precedes that the tidier left standing.
    func cut(_ tidied: String, saying words: [String], from start: Int) -> [PausedText] {
        let range = start..<(start + words.count)
        let opening = pauses[range.lowerBound] ?? .zero
        let places = pauses.keys.filter { $0 > range.lowerBound && $0 < range.upperBound }.sorted()
        guard !places.isEmpty else { return [PausedText(text: tidied, pause: opening)] }
        let written = WordTokens.tokens(tidied, .display)
        let landed = WordErrorRate.measure(
            reference: words.map { WordShape($0).key }, hypothesis: written.map { WordShape($0.text).key }
        ).matchedColumns
        var cuts: [PausedText] = []
        var copied = tidied.startIndex
        var pause = opening
        for place in places {
            guard let column = landed[place - range.lowerBound], column > 0 else { continue }
            let word = written[column].range.lowerBound
            guard word > copied, !Self.isLaidOut(tidied, before: word) else { continue }
            cuts.append(PausedText(text: Self.withoutTrailingSpace(tidied[copied..<word]), pause: pause))
            copied = word
            pause = pauses[place] ?? .zero
        }
        return cuts + [PausedText(text: String(tidied[copied...]), pause: pause)]
    }

    /// Whether the word already opens a line or a list's item, which is the tidier's own layout.
    private static func isLaidOut(_ text: String, before word: String.Index) -> Bool {
        let line =
            text[..<word].split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).last ?? ""
        guard !line.allSatisfy(\.isWhitespace) else { return true }
        let opening = Draft(keepingLineBreaks: line + "x")
        return opening.words.count == 2 && opening.words[0].isListMark
    }

    private static func withoutTrailingSpace(_ text: Substring) -> String {
        String(text.reversed().drop { $0 == " " }.reversed())
    }
}
