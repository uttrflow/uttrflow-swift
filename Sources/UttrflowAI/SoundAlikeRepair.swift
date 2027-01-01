import UttrflowCore
import UttrflowDictionary

/// Replaces a word with one said the same where the model finds the sentence far likelier with it. See `Docs/cleanup.md`.
struct SoundAlikeRepair: Sendable {
    /// The most words read as one sentence, so a long unpunctuated run is weighed in short lines.
    static let longestSentence = 30

    let tuning: TidyTuning
    /// What may hold the word as heard: the screen, the user's dictionary and the shipped terms.
    let sources: [any CandidateSource]

    /// One other spelling of one word, and the line it makes.
    private struct Swap {
        let index: Int
        let written: String
        let line: Int
        let heardLine: Int
    }

    /// The request with each settled sound-alike written in, and what changed; the same request where nothing led by enough.
    func repaired(
        _ request: TransformationRequest
    ) async -> (request: TransformationRequest, rewrites: [CleaningRecord.Rewrite]) {
        let heard = request.transcription
        guard Self.reads(request) else { return (request, []) }
        let words = Draft(transcription: heard).words
        let texts = words.map(\.text)
        let (lines, swaps) = Self.swaps(in: texts, skipping: Set(words.indices.filter { words[$0].settled }))
        guard !swaps.isEmpty else { return (request, []) }
        let scores = await tuning.logLikelihoods(lines)
        guard scores.count == lines.count else { return (request, []) }

        var chosen: [Int: String] = [:]
        for (index, offered) in Dictionary(grouping: swaps, by: \.index) {
            func gain(_ swap: Swap) -> Double { scores[swap.line] - scores[swap.heardLine] }
            guard let best = offered.max(by: { gain($0) < gain($1) }), gain(best) >= tuning.lead,
                await !isVouchedFor(texts[index], in: request.situation)
            else { continue }
            chosen[index] = best.written
        }
        let rewrites = chosen.keys.sorted().map {
            CleaningRecord.Rewrite(from: texts[$0], to: chosen[$0] ?? texts[$0])
        }
        return (request.replacing(heard.writing(chosen)), rewrites)
    }

    /// Whether the request is English prose: repaired where grammar is, never in code, and only for ASCII words that hold no Hindi.
    private static func reads(_ request: TransformationRequest) -> Bool {
        let text = request.transcription.text
        return !CaretJoin.codeDestinations.contains(request.situation.destination)
            && DestinationFormatter.standard(for: request.situation).grammar == .repair
            && text.unicodeScalars.allSatisfy(\.isASCII)
            && !WordCorrectionEngine.speaksHindi(WordTokens.words(text, .display))
    }

    /// Whether the screen, the dictionary or a shipped term spells the word as heard, so a sentence cannot argue it away.
    private func isVouchedFor(_ word: String, in situation: Situation) async -> Bool {
        let core = WordShape(word).core
        for source in sources where await source.vouches(for: core, in: situation) { return true }
        return false
    }

    /// Every line to weigh: each sentence holding a word with a sound-alike as heard, then once per other spelling.
    private static func swaps(
        in words: [String], skipping settled: Set<Int>
    ) -> (lines: [String], swaps: [Swap]) {
        var lines: [String] = []
        var swaps: [Swap] = []
        for sentence in sentences(in: words) {
            let heardLine = lines.count
            for index in sentence where !settled.contains(index) {
                let others = SoundAlikes.spellings(for: words[index])
                guard !others.isEmpty, !HeardWordFit.isName(index..<(index + 1), in: words) else { continue }
                for other in others {
                    if lines.count == heardLine { lines.append(line(words[sentence])) }
                    var swapped = words[sentence]
                    swapped[index] = other
                    swaps.append(Swap(index: index, written: other, line: lines.count, heardLine: heardLine))
                    lines.append(line(swapped))
                }
            }
        }
        return (lines, swaps)
    }

    /// The ranges read alone: up to each sentence's end, or `longestSentence` words.
    static func sentences(in words: [String]) -> [Range<Int>] {
        var ranges: [Range<Int>] = []
        var start = 0
        for index in words.indices {
            let ends = words[index].last.map { ".?!".contains($0) } == true
            guard ends || index + 1 - start >= longestSentence || index + 1 == words.count else { continue }
            ranges.append(start..<(index + 1))
            start = index + 1
        }
        return ranges
    }

    /// The words as one written sentence, opened with a capital and closed, because the model reads unfinished text as less likely.
    private static func line(_ words: ArraySlice<String>) -> String {
        let text = words.joined(separator: " ")
        let opened = text.prefix(1).uppercased() + text.dropFirst()
        return opened.last.map { ".?!".contains($0) } == true ? opened : opened + "."
    }
}

/// The other spellings a heard word could have been written with, said the same.
enum SoundAlikes {
    /// Contractions and the words said the same, which the pronunciation lexicon does not pair.
    private static let contracted: [[String]] = [
        ["its", "it's"], ["lets", "let's"], ["your", "you're"], ["whose", "who's"],
        ["there", "their", "they're"],
    ]
    /// Number words, whose form the number passes decide.
    private static let counted: Set<String> = ["two", "four", "eight"]
    /// The endings and openings British and American spellings write differently, as the American one.
    private static let regionalEndings = [
        ("tres", "ters"), ("bre", "ber"), ("tre", "ter"), ("lour", "lor"), ("ise", "ize"),
    ]
    private static let regionalOpenings = [
        ("tyre", "tire"), ("cheque", "check"), ("grey", "gray"), ("kerb", "curb"),
    ]

    /// The word rewritten as each of its sound-alikes, its marks and its capital kept; none for a filler, a number or a word English does not list.
    static func spellings(for word: String) -> [String] {
        let shape = WordShape(word)
        let key = shape.key.replacing("\u{2019}", with: "'")
        guard !key.isEmpty, !counted.contains(key), !FillersPass.isFiller(key),
            key.contains("'") || LexicalClass.isKnownEnglishWord(key),
            NumberWords.hindiCardinal([key][...]) == nil
        else { return [] }
        let listed = GeneralVocabulary.homophones(of: shape.core)
        let group = contracted.first { $0.contains(key) } ?? []
        let others = listed + group.filter { $0 != key && !listed.contains($0) }
        let isCapital = shape.core.first?.isUppercase == true
        return others.filter { american($0) != american(key) }.map {
            shape.replacingCore(with: isCapital ? $0.prefix(1).uppercased() + $0.dropFirst() : $0)
        }
    }

    /// The word as American English spells it, so "grey" and "gray" read as one word rather than two that sound alike.
    static func american(_ word: String) -> String {
        var word = word
        if let (from, to) = regionalOpenings.first(where: { word.hasPrefix($0.0) }) {
            word = to + word.dropFirst(from.count)
        }
        if let (from, to) = regionalEndings.first(where: { word.hasSuffix($0.0) }) {
            word = word.dropLast(from.count) + to
        }
        return word
    }
}

extension Transcription {
    /// The same speech with the words at these places of its draft written differently, every word keeping its score and its time.
    func writing(_ chosen: [Int: String]) -> Transcription {
        guard !chosen.isEmpty else { return self }
        let draft = Draft(transcription: self)
        let words = draft.words.enumerated().map { index, word in
            TranscribedWord(
                text: chosen[index] ?? word.text, confidence: word.confidence, settled: word.settled,
                start: word.start, end: word.end)
        }
        // Rebuilt around the words, so the recogniser's own spacing and line breaks stand.
        var text = ""
        var copied = self.text.startIndex
        for (index, token) in WordTokens.tokens(self.text, .display).enumerated() {
            text += self.text[copied..<token.range.lowerBound] + (chosen[index] ?? token.text)
            copied = token.range.upperBound
        }
        text += self.text[copied...]
        let isScored = EvidencePolicy.unscored(draft, in: .dictionarySpellings) == nil
        let segment = TranscriptionSegment(text: text, start: .zero, end: audioDuration, words: words)
        return Transcription(
            text: text, detectedLanguage: detectedLanguage,
            segments: isScored ? [segment] : [], audioDuration: audioDuration, effort: effort,
            vocabularyPrompt: vocabularyPrompt, conditioning: conditioning, leadingSilence: leadingSilence,
            trailingSilence: trailingSilence)
    }
}

extension TransformationRequest {
    /// The same request for these words.
    func replacing(_ transcription: Transcription) -> TransformationRequest {
        TransformationRequest(
            transcription: transcription, context: context, profile: profile, situation: situation,
            scope: scope, vocabulary: vocabulary, precedingPiece: precedingPiece)
    }
}
