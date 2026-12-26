// The recognised windows of one dictation, joined into the one text it is tidied as. See `Docs/cleanup-design.md` §7.
import UttrflowAI
import UttrflowCore

/// One window of a recording as recognised and corrected, and the stretch of the recording it holds.
struct HeardWindow: Sendable {
    let heard: Transcription
    let corrected: CorrectedTranscript
    let span: Range<Duration>
}

/// The whole dictation as heard and corrected, before any of it is tidied.
struct HeardWhole: Sendable {
    let heard: Transcription
    let corrected: CorrectedTranscript
    /// The index of the heard word each window after the first opens with, and the quiet measured before it.
    let joints: [(word: Int, pause: Duration)]

    /// The words the tidier reads: the heard ones with the dictionary's spellings in them.
    var spoken: Transcription { heard.saying(corrected) }

    /// The whole with `crossings`, the corrections that span a joint, applied beside the windows' own.
    func correcting(_ crossings: [DictationCorrection]) -> HeardWhole {
        guard !crossings.isEmpty else { return self }
        let words = heard.text.spokenWords
        let applied = DictationCorrection.applying(
            (corrected.corrections + crossings).map { $0.bare(in: words) }, to: heard.text)
        return HeardWhole(heard: heard, corrected: applied.holding(corrected.held), joints: joints)
    }

    /// The pause at each joint, by the spoken word after it; a joint inside a corrected word has no place.
    var spokenJoints: [Int: Duration] {
        var places: [Int: Duration] = [:]
        for joint in joints
        where !corrected.corrections.contains(where: {
            $0.wordRange.lowerBound < joint.word && $0.wordRange.upperBound > joint.word
        }) {
            let shift = corrected.corrections.filter { $0.wordRange.upperBound <= joint.word }
                .reduce(0) { $0 + $1.wrote.spokenWordCount - $1.wordRange.count }
            places[joint.word + shift] = joint.pause
        }
        return places
    }
}

extension PieceJoiner {
    /// The windows as one transcript, timed on the recording's clock; a joint the sentence runs through loses the stop the cut gave it.
    static func whole(
        _ windows: [HeardWindow], under formatter: DestinationFormatter, going situation: Situation
    ) -> HeardWhole {
        let worded = windows.filter { !$0.heard.text.isBlank }
        guard var last = worded.first else {
            return HeardWhole(heard: Transcription(text: ""), corrected: .unchanged(""), joints: [])
        }
        var texts: [Transcription] = []
        for next in worded.dropFirst() {
            let (ended, opened) = joint(last, next, under: formatter, going: situation)
            texts.append(ended.heard.placed(at: ended.span.lowerBound))
            last = opened
        }
        texts.append(last.heard.placed(at: last.span.lowerBound))

        var corrections: [DictationCorrection] = []
        var held: [Range<Int>] = []
        var joints: [(word: Int, pause: Duration)] = []
        var words = 0
        for (index, window) in worded.enumerated() {
            if index > 0 {
                let before = worded[index - 1]
                let between = max(.zero, window.span.lowerBound - before.span.upperBound)
                joints.append((words, before.heard.trailingSilence + between + window.heard.leadingSilence))
            }
            let said = window.heard.text.spokenWords
            corrections += window.corrected.corrections.map { $0.bare(in: said).shifted(by: words) }
            held += window.corrected.held.map { ($0.lowerBound + words)..<($0.upperBound + words) }
            words += window.heard.text.spokenWordCount
        }
        let heard = Transcription(
            text: texts.map(\.text).joined(separator: " "),
            detectedLanguage: worded[0].heard.detectedLanguage, segments: texts.flatMap(\.segments),
            audioDuration: worded.reduce(.zero) { $0 + $1.heard.audioDuration },
            leadingSilence: worded[0].heard.leadingSilence,
            trailingSilence: worded[worded.count - 1].heard.trailingSilence)
        let corrected =
            corrections.isEmpty
            ? .unchanged(heard.text) : DictationCorrection.applying(corrections, to: heard.text)
        return HeardWhole(heard: heard, corrected: corrected.holding(held), joints: joints)
    }

    /// The two windows either side of a joint, the first without its stop and the second without its capital where one sentence runs through.
    private static func joint(
        _ before: HeardWindow, _ after: HeardWindow, under formatter: DestinationFormatter,
        going situation: Situation
    ) -> (HeardWindow, HeardWindow) {
        let (head, tail) = (before.corrected.text, after.corrected.text)
        let stopped = before.heard.text.trimmingCharacters(in: .whitespacesAndNewlines).last == "."
        let runsOn =
            sentenceRunsOn(head, into: tail, stopWritten: stopped)
            || unitRunsAcross(head, into: tail, under: formatter, going: situation)
            || groupRunsAcross(head, into: tail)
        // A place that ends no sentence with a stop, such as a terminal, takes none from a cut either.
        let ended =
            runsOn || formatter.terminalStop == .never
            ? before.hearing(before.heard.replacingLastWord(withoutSentenceStop)) : before
        let open = WordTokens.words(before.heard.text, .display).last.map { !WordShape($0).endsSentence }
        // A label cut inside its quotation keeps its capitals: "Save | As".
        let quoted = !before.heard.text.count { $0 == "\"" }.isMultiple(of: 2)
        guard runsOn || open == true, !quoted else { return (ended, after) }
        let context = head + "\n" + tail
        return (
            ended, after.hearing(after.heard.replacingFirstWord { lowercasedOpening($0, in: context) })
        )
    }
}

extension HeardWindow {
    /// The same window with its heard words marked or cased another way; the words' count never changes.
    fileprivate func hearing(_ heard: Transcription) -> HeardWindow {
        HeardWindow(heard: heard, corrected: corrected, span: span)
    }
}

extension DictationCorrection {
    /// The same correction, indexing words `offset` further into a longer text.
    fileprivate func shifted(by offset: Int) -> Self {
        Self(
            heard: heard, wrote: wrote,
            wordRange: (wordRange.lowerBound + offset)..<(wordRange.upperBound + offset),
            entryID: entryID, reason: reason, heardConfidence: heardConfidence, evidence: evidence)
    }

    /// The correction without the marks of the heard words it replaced, so applying it again never doubles them.
    fileprivate func bare(in words: [Substring]) -> Self {
        guard wordRange.lowerBound >= 0, wordRange.upperBound <= words.count, !wordRange.isEmpty else {
            return self
        }
        let opening = SpokenToken(words[wordRange.lowerBound]).leading
        let closing = SpokenToken(words[wordRange.upperBound - 1]).trailing
        guard opening.count + closing.count < wrote.count, wrote.hasPrefix(opening), wrote.hasSuffix(closing)
        else { return self }
        return Self(
            heard: heard, wrote: String(wrote.dropFirst(opening.count).dropLast(closing.count)),
            wordRange: wordRange, entryID: entryID, reason: reason, heardConfidence: heardConfidence,
            evidence: evidence)
    }
}

extension Transcription {
    /// The same speech timed from where its window begins in the recording.
    fileprivate func placed(at offset: Duration) -> Transcription {
        guard offset > .zero else { return self }
        return with(
            text: text,
            segments: segments.map { segment in
                TranscriptionSegment(
                    text: segment.text, start: segment.start + offset, end: segment.end + offset,
                    words: segment.words.map {
                        $0.timed(start: $0.start.map { $0 + offset }, end: $0.end.map { $0 + offset })
                    }, reliability: segment.reliability)
            })
    }

    /// The same speech with its last word written another way, in the text and in the timed word that spells it.
    fileprivate func replacingLastWord(_ change: (String) -> String) -> Transcription {
        guard let word = WordTokens.tokens(text, .display).last else { return self }
        let changed = change(word.text)
        guard changed != word.text else { return self }
        var segments = segments
        if let index = segments.lastIndex(where: { $0.words.contains { !$0.text.isBlank } }),
            let position = segments[index].words.lastIndex(where: { !$0.text.isBlank })
        {
            segments[index] = segments[index].writing(change, at: position)
        }
        return with(text: text.replacingCharacters(in: word.range, with: changed), segments: segments)
    }

    /// The same speech with its first word written another way, in the text and in the timed word that spells it.
    fileprivate func replacingFirstWord(_ change: (String) -> String) -> Transcription {
        guard let word = WordTokens.tokens(text, .display).first else { return self }
        let changed = change(word.text)
        guard changed != word.text else { return self }
        var segments = segments
        if let index = segments.firstIndex(where: { $0.words.contains { !$0.text.isBlank } }),
            let position = segments[index].words.firstIndex(where: { !$0.text.isBlank })
        {
            segments[index] = segments[index].writing(change, at: position)
        }
        return with(text: text.replacingCharacters(in: word.range, with: changed), segments: segments)
    }

    private func with(text: String, segments: [TranscriptionSegment]) -> Transcription {
        Transcription(
            text: text, detectedLanguage: detectedLanguage, segments: segments,
            audioDuration: audioDuration, leadingSilence: leadingSilence, trailingSilence: trailingSilence)
    }
}

extension TranscriptionSegment {
    /// The segment with one word written another way, keeping its score and its place in the audio.
    fileprivate func writing(_ change: (String) -> String, at position: Int) -> TranscriptionSegment {
        var words = words
        let word = words[position]
        words[position] = TranscribedWord(
            text: change(word.text), confidence: word.confidence, settled: word.settled, start: word.start,
            end: word.end, tokens: word.tokens)
        return TranscriptionSegment(
            text: words.map(\.text).joined(separator: " "), start: start, end: end, words: words,
            reliability: reliability)
    }
}
