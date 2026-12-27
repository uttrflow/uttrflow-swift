// Which of the words read so far no later audio is expected to change, and where the audio is cut after them. See `Docs/early-transcription.md`.
import UttrflowAI
import UttrflowCore

/// The words settled by a reading, and the audio that said them.
struct SettledSpeech: Equatable {
    /// How many of the reading's words are settled.
    let words: Int
    /// Where the audio after them begins, in samples of the open audio.
    let samples: Int

    /// Open audio longer than this is settled inside a sentence, so that what waits for the release stays short.
    static let longestOpen = Duration.seconds(10)
    /// Open audio longer than this is settled without a second reading that agrees.
    static let longestDisputed = Duration.seconds(20)
    /// The words a settled one needs after it: a sentence is known to have ended once the next has begun.
    static let following = 2
    /// The speech a cut leaves after it; a word or two alone is misheard.
    static let leastAfter = Duration.seconds(1)

    init(words: Int, samples: Int) {
        self.words = words
        self.samples = samples
    }

    /// What `heard`, a reading of `audio`, settles where the reading before it began with the same words; nil when nothing.
    init?(in heard: Transcription, agreeingWith before: [String], of audio: AudioSamples) {
        let words = heard.segments.flatMap(\.words)
        let texts = words.map(\.text)
        guard texts == heard.text.spokenWords.map(String.init), words.allSatisfy({ $0.end != nil }) else {
            return nil
        }
        let agreed =
            audio.duration > Self.longestDisputed
            ? texts.count : zip(texts, before).prefix { $0 == $1 }.count
        let places = (1..<max(1, agreed - Self.following + 1)).filter { place in
            (words[place].start ?? .zero) + Self.leastAfter <= audio.duration
        }
        guard let place = Self.place(among: places, in: words, longEnough: audio.duration > Self.longestOpen)
        else { return nil }
        self.words = place
        samples = Self.quietest(
            between: words[place - 1].end ?? .zero, and: words[place].start ?? .zero, in: audio)
    }

    /// The last sentence end; in long audio with none, the last clause end, else the widest gap between two words.
    private static func place(among places: [Int], in words: [TranscribedWord], longEnough: Bool) -> Int? {
        let texts = words.map(\.text)
        let ending = places.last { place in
            Abbreviations.endsSentence(texts[place - 1], followedBy: texts[place])
                && !SentenceBoundaryEvidence.sentenceRunsOn(
                    texts[..<place].joined(separator: " "), into: texts[place...].joined(separator: " "),
                    stopWritten: true)
        }
        if let ending { return ending }
        guard longEnough else { return nil }
        if let clause = places.last(where: { WordShape(texts[$0 - 1]).endsClause }) { return clause }
        return places.max { gap(before: $0, in: words) <= gap(before: $1, in: words) }
    }

    private static func gap(before place: Int, in words: [TranscribedWord]) -> Duration {
        (words[place].start ?? .zero) - (words[place - 1].end ?? .zero)
    }

    /// The middle of the quietest stretch between two words, since the times of words are only near.
    private static func quietest(between end: Duration, and start: Duration, in audio: AudioSamples) -> Int {
        let rate = Double(audio.sampleRate)
        let stretch = Int(0.12 * rate)
        let slack = 0.1
        let from = max(0, Int((end.inSeconds - slack) * rate))
        let to = min(audio.samples.count, max(from + stretch, Int((start.inSeconds + slack) * rate)))
        let energy = { (at: Int) in audio.samples[at..<min(at + stretch, to)].reduce(0) { $0 + $1 * $1 } }
        let quietest = stride(from: from, through: max(from, to - stretch), by: stretch / 6)
            .min { energy($0) < energy($1) }
        return (quietest ?? from) + stretch / 2
    }
}

extension Transcription {
    /// The words up to a place and those after it, each keeping its score, its time and what the decoder said of its segment.
    func split(afterWord count: Int) -> (before: Transcription, after: Transcription) {
        var before: [TranscriptionSegment] = []
        var after: [TranscriptionSegment] = []
        var left = count
        for segment in segments {
            let (head, tail) = (segment.words.prefix(left), segment.words.dropFirst(left))
            left -= head.count
            if !head.isEmpty { before.append(segment.holding(Array(head))) }
            if !tail.isEmpty { after.append(segment.holding(Array(tail))) }
        }
        return (holding(before), holding(after))
    }

    private func holding(_ segments: [TranscriptionSegment]) -> Transcription {
        Transcription(
            text: segments.map(\.text).joined(separator: " "), detectedLanguage: detectedLanguage,
            segments: segments, audioDuration: segments.last?.end ?? .zero, vocabularyPrompt: vocabularyPrompt,
            conditioning: conditioning)
    }
}

extension TranscriptionSegment {
    fileprivate func holding(_ words: [TranscribedWord]) -> TranscriptionSegment {
        TranscriptionSegment(
            text: words.map(\.text).joined(separator: " "), start: words.first?.start ?? start,
            end: words.last?.end ?? end, words: words, reliability: reliability)
    }
}
