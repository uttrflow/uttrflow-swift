// A long dictation's heard words laid out in time and cut into the windows a finished recording is recognised in.
import UttrflowCore

/// Words at an even speaking pace, with silences where the speaker ends a sentence, ends a paragraph or stops to think.
struct HeardTranscript {
    /// One word with the silence before it and its place in the dictation, in seconds.
    private struct Word {
        var text: String
        let isMisheard: Bool
        let silence: Double
        let start: Double
        var end: Double { start + HeardTranscript.wordLength }
    }

    /// 150 words a minute, sentence gaps aside.
    static let wordLength = 0.4
    static let sentenceGap = 0.4
    static let paragraphGap = 1.0
    /// Longer than the silence that ends a sentence, so a pause to think is one the clean-up has to judge.
    static let thinkingPause = 1.5

    private var words: [Word] = []

    /// Lays out paragraphs of marked words; a pause is heard as a stop and a capital, as the recogniser tends to write it.
    init(_ paragraphs: [[String]]) {
        for paragraph in paragraphs {
            var silence = words.isEmpty ? 0 : Self.paragraphGap
            var paused = false
            for word in paragraph {
                if word == LongDictation.pauseMark {
                    closeSentence()
                    (silence, paused) = (Self.thinkingPause, true)
                    continue
                }
                let text = word.replacingOccurrences(of: LongDictation.misheardMark, with: "")
                words.append(
                    Word(
                        text: paused ? WordShape.capitalised(text) : text,
                        isMisheard: word.contains(LongDictation.misheardMark), silence: silence,
                        start: (words.last?.end ?? 0) + silence))
                silence = SeamScore.endsSentence(text) ? Self.sentenceGap : 0
                paused = false
            }
        }
    }

    /// Puts a stop after the last word, in place of a comma, unless it ends a sentence already.
    private mutating func closeSentence() {
        guard let text = words.last?.text, !SeamScore.endsSentence(text) else { return }
        words[words.count - 1].text = (text.hasSuffix(",") ? String(text.dropLast()) : text) + "."
    }

    /// The words in windows cut by the shipping rule: at the longest silence once a window is comfortably long.
    func windows(under windowing: SpeechWindowing = .standard) -> [Transcription] {
        guard let last = words.last else { return [] }
        var windows: [Transcription] = []
        var first = 0
        while last.end - words[first].start > windowing.maximumLength {
            let opened = words[first].start
            let span = windowing.comfortableLength...windowing.maximumLength
            let cuts = words.indices.filter { $0 > first && span.contains(words[$0].start - opened) }
            // The later of two equal silences makes the longer window, as in a recording.
            guard let cut = cuts.max(by: { (words[$0].silence, $0) < (words[$1].silence, $1) }) else { break }
            windows.append(window(first..<cut))
            first = cut
        }
        return windows + [window(first..<words.count)]
    }

    private func window(_ range: Range<Int>) -> Transcription {
        // A cut falls in the middle of its silence, so each side keeps half of it.
        let leading = words[range.lowerBound].silence / 2
        let trailing = range.upperBound < words.count ? words[range.upperBound].silence / 2 : 0
        let opened = words[range.lowerBound].start - leading
        let recognised = words[range].map { word in
            TranscribedWord(
                text: word.text, confidence: word.isMisheard ? EvaluationCase.doubtfulConfidence : 1,
                start: .seconds(word.start - opened), end: .seconds(word.end - opened))
        }
        let text = recognised.map(\.text).joined(separator: " ")
        let end = words[range.upperBound - 1].end - opened
        return Transcription(
            text: text, detectedLanguage: DetectedLanguage(code: .english),
            segments: [
                TranscriptionSegment(
                    text: text, start: .seconds(leading), end: .seconds(end), words: recognised)
            ]
        ).surrounded(by: .seconds(leading), and: .seconds(trailing))
    }
}
