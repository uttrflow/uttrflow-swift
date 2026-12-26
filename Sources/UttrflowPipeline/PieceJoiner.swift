import UttrflowAI
import UttrflowCore

/// Joins the pieces of one dictation, laying out what only the seam between two of them can show. See `Docs/cleanup-design.md` §7.
enum PieceJoiner {
    static let id: PassID = "pieceJoiner"

    /// The finished transcript before seam stops are restored, with the affected seam positions retained.
    static func snippetInput(
        _ pieces: [Piece], under formatter: DestinationFormatter, grouping: DigitGrouping? = nil,
        using text: String, pauseLength: PauseLength = .usual
    ) -> SeamSnippetInput {
        guard pieces.count > 1 else { return SeamSnippetInput(text: text, removableStops: [], source: text) }
        let texts = pieces.map(\.cleaned.text)
        let seamed = seamed(
            texts, heard: pieces.map(\.heard.text), tidiedBy: pieces.map(\.cleaned.producedBy),
            under: formatter, grouping: grouping, pauses: pausesBefore(pieces), pauseLength: pauseLength)
        var removableStops: [Int] = []
        var original = ""
        for index in pieces.indices {
            if index > 0 { original += " " }
            original += seamed[index]
            if index < pieces.count - 1,
                String(seamed[index]) != String(texts[index]),
                let last = original.last, ".!?".contains(last)
            {
                removableStops.append(original.count - 1)
            }
        }
        // The message's finishing cases the openings and adds a closing stop, which leaves every seam stop in place.
        let head = String(text.prefix(original.count))
        let exact =
            head.lowercased() == original.lowercased() && head.count == original.count
            && text.dropFirst(original.count).allSatisfy { ".!?".contains($0) }
        return SeamSnippetInput(text: text, removableStops: exact ? removableStops : [], source: text)
    }

    /// The pause before each piece: the quiet closing the piece before it plus the quiet opening it.
    private static func pausesBefore(_ pieces: [Piece]) -> [Duration] {
        pieces.indices.map { index in
            index == 0
                ? Duration.zero : pieces[index - 1].heard.trailingSilence + pieces[index].heard.leadingSilence
        }
    }

    /// Every piece as one, with the corrections' word ranges moved to where their piece begins.
    static func join(
        _ pieces: [Piece], under formatter: DestinationFormatter, grouping: DigitGrouping? = nil,
        steps: CleaningSteps = .default, pauseLength: PauseLength = .usual
    ) -> Piece {
        guard pieces.count > 1, let first = pieces.first else {
            return pieces.first
                ?? Piece(
                    heard: Transcription(text: ""), corrected: .unchanged(""),
                    cleaned: TransformationResult(text: "", producedBy: .rules))
        }
        var corrections: [DictationCorrection] = []
        var held: [Range<Int>] = []
        var wordsBefore = 0
        var heardText: [String] = []
        var correctedText: [String] = []
        var producedBy = first.cleaned.producedBy
        for piece in pieces {
            corrections += piece.corrected.corrections.map { $0.shifted(by: wordsBefore) }
            held += piece.corrected.held.map { ($0.lowerBound + wordsBefore)..<($0.upperBound + wordsBefore) }
            wordsBefore += piece.heard.text.spokenWordCount
            heardText.append(piece.heard.text)
            correctedText.append(piece.corrected.text)
            // Any piece the model left to the rules makes the whole a rules result.
            if piece.cleaned.producedBy != producedBy { producedBy = .rules }
        }
        let heard = Transcription(
            text: heardText.joined(separator: " "),
            detectedLanguage: first.heard.detectedLanguage,
            segments: pieces.flatMap(\.heard.segments),
            audioDuration: pieces.reduce(.zero) { $0 + $1.heard.audioDuration },
            leadingSilence: first.heard.leadingSilence,
            trailingSilence: pieces.last?.heard.trailingSilence ?? .zero)
        let pauses = pausesBefore(pieces)
        return Piece(
            heard: heard,
            corrected: CorrectedTranscript(
                text: correctedText.joined(separator: " "), corrections: corrections, held: held),
            cleaned: TransformationResult(
                text: laidOut(
                    seamed(
                        pieces.map(\.cleaned.text), heard: heardText,
                        tidiedBy: pieces.map(\.cleaned.producedBy), under: formatter, grouping: grouping,
                        pauses: pauses, pauseLength: pauseLength),
                    under: formatter, steps: steps, pauses: pauses),
                producedBy: producedBy, entriesTaken: pieces.flatMap(\.cleaned.entriesTaken)))
    }

    /// Every piece but the last ended as a sentence the way the place ends one; the message's own stop is the cleaner's.
    static func seamed(
        _ pieces: [String], heard: [String] = [], tidiedBy tidiers: [TransformerKind] = [],
        under formatter: DestinationFormatter, grouping: DigitGrouping? = nil,
        pauses: [Duration] = [], pauseLength: PauseLength = .usual
    ) -> [String] {
        // An amount joined across a seam takes the person's grouping where given, else the place's.
        let joined = layingOutBulletsAcrossSeams(
            recleaningMarksAcrossSeams(
                joiningSpokenMarksAcrossSeams(
                    joiningAmountsAcrossSeams(pieces, heard: heard, grouping: grouping ?? formatter.digits))),
            under: formatter)
        // A piece tidied to nothing has no seam, so each seam is judged against the next piece with words.
        let worded = joined.indices.filter { !joined[$0].allSatisfy(\.isWhitespace) }
        let heard = heard.count == joined.count ? worded.map { heard[$0] } : []
        // A stop the recogniser or a model wrote is a judgement the seam keeps; one the rules closed a piece with is not.
        let judged = worded.indices.map { position in
            (heard.indices.contains(position) && heardStopEnding(heard: heard[position]))
                || (tidiers.count == joined.count && tidiers[worded[position]] != .rules)
        }
        var seamed = joined
        // A seam timed shorter than the pause that ends a sentence was cut for the window's length, not for a sentence end.
        let sentencePause = PauseStopPass.sentencePause(for: pauseLength)
        let short = worded.indices.dropLast().map { position in
            guard pauses.count == joined.count else { return false }
            let seam = pauses[(worded[position] + 1)...worded[position + 1]].reduce(Duration.zero, +)
            return seam > .zero && seam < sentencePause
        }
        let ended = seamedWorded(
            worded.map { joined[$0] }, heard: heard, judged: judged, cutShort: short, under: formatter)
        for (position, text) in ended.enumerated() {
            seamed[worded[position]] = text
        }
        return seamed
    }

    /// Seams pieces that all have words; each seam is judged once, and that verdict both ends the piece before it and opens the one after.
    private static func seamedWorded(
        _ pieces: [String], heard: [String], judged: [Bool], cutShort: [Bool],
        under formatter: DestinationFormatter
    ) -> [String] {
        let runsOn = pieces.indices.dropLast().map { index in
            opensEmailWithGreeting(pieces[index], at: index, under: formatter)
                || sentenceRunsOn(pieces[index], into: pieces[index + 1], stopWritten: judged[index])
                || (cutShort[index] && !judged[index])
                || groupRunsAcross(
                    pieces[index], into: pieces[index + 1],
                    previousWasHeardEndingOnScale: heardScaleEnding(heard, at: index))
        }
        return pieces.enumerated().map { index, text in
            var seamed = text
            // Each piece on its own line, so the opening word itself never reads as a name capitalised mid-line.
            if index > 0, runsOn[index - 1] {
                seamed = lowercasedOpening(seamed, in: pieces[index - 1] + "\n" + seamed)
            }
            guard index < pieces.count - 1 else { return seamed }
            return endedAtSeam(seamed, before: pieces[index + 1], runsOn: runsOn[index], under: formatter)
        }
    }

    /// Whether the piece is an email's opening greeting word alone, "Hi" | "Priya", which a pause cuts from the name it greets and leaves without a stop.
    private static func opensEmailWithGreeting(
        _ text: String, at index: Int, under formatter: DestinationFormatter
    ) -> Bool {
        index == 0 && formatter.destination == .email && TerminalStopPass.isGreetingOpener(text)
    }

    /// Whether the passes that read a spoken unit or notation command read one across the cut, so only one piece writes it.
    static func unitRunsAcross(
        _ head: String, into tail: String, under formatter: DestinationFormatter, going situation: Situation
    ) -> Bool {
        // A tag in a markup document is read from its "open" to its "close", further than any number reaches.
        let inMarkup =
            MarkupPosition.at(situation.insertion.precedingText, language: situation.intent.language) != nil
        let headWords = unitWords(of: WordTokens.words(head, .display), inMarkup: inMarkup)
        let tailWords = WordTokens.words(tail, .display).prefix(
            inMarkup ? longestSpokenTag : longestSpokenUnit)
        guard !headWords.isEmpty, !tailWords.isEmpty else { return false }
        // A mark that ends a sentence closes the head, so no number, time or address runs on from it into the tail.
        let headSaid = Array(headWords)
        if endsSentence(headSaid, at: headSaid.count - 1) { return false }
        let pieceReaders = CleaningPipeline.piece(
            numbers: formatter.numbers, digits: situation.digits(for: formatter),
            insertionPoint: situation.insertion, destination: formatter.destination,
            intent: situation.intent, mode: situation.adapterMode, writesNotation: false
        ).passes
        let units = CleaningPipeline(passes: pieceReaders.filter { unitReaders.contains($0.id) })
        let series = CleaningPipeline(passes: pieceReaders.filter { $0.id == .layoutWords })
        func read(_ words: [String]) -> [String] {
            // A capital the date gives its month counts, so "march | third" is read as the one date.
            WordTokens.words(units.run(Draft(text: words.joined(separator: " "))).text, .display)
        }
        if letteredSeriesRunsAcross(head, into: tail, reading: series) { return true }
        if markNameRunsAcross(head, into: tail, reading: read) { return true }
        let headRead = read(Array(headWords))
        let apart = headRead + read(Array(tailWords))
        let together = read(Array(headWords + tailWords))
        guard together.map({ WordShape($0).core }) != apart.map({ WordShape($0).core }) else { return false }
        let shapes = apart.map(WordShape.init)
        let cued = NumberFormsPass.hasLabelCue(
            at: headRead.count - 1, keys: shapes.map(\.key), shapes: shapes)
        return cued || !gluesDigitGroups(together, from: apart, at: headRead.count)
    }

    /// Whether an everyday mark name the tail says once is read as the mark only with the head's sentence before it, where the head says it too: a name said again in one sentence is a mark.
    private static func markNameRunsAcross(
        _ head: String, into tail: String, reading read: ([String]) -> [String]
    ) -> Bool {
        let sentenceHead = Array(lastSentence(of: WordTokens.words(head, .display)))
        let sentenceTail = Array(firstSentence(of: WordTokens.words(tail, .display)))
        return SpokenPunctuationPass.ordinaryNames.contains { name in
            let key = name.joined(separator: " ")
            func said(_ words: [String]) -> Int { words.count { WordShape($0).key == key } }
            guard said(sentenceHead) > 0, said(sentenceTail) == 1 else { return false }
            return said(read(sentenceHead + sentenceTail)) < said(read(sentenceHead))
                + said(read(sentenceTail))
        }
    }

    /// Whether the head opens a lettered item series ("item a") that the tail goes on with, so the series is read from the whole head: a series is longer than the window a number is read in.
    private static func letteredSeriesRunsAcross(
        _ head: String, into tail: String, reading layout: CleaningPipeline
    ) -> Bool {
        let headWords = WordTokens.words(head, .display)
        guard LayoutWordsPass.mayOpenSeries(headWords) else { return false }
        func read(_ text: String) -> String { layout.run(Draft(text: text)).text }
        return read(head + " " + tail) != read(head) + " " + read(tail)
    }

    /// Whether reading across the cut only fused two two-digit numbers into a year-like number ("20" "30"), not a century half and a second half that is no round ten.
    private static func gluesDigitGroups(_ together: [String], from apart: [String], at cut: Int) -> Bool {
        guard cut > 0, cut < apart.count, together.count == apart.count - 1 else { return false }
        let (before, after) = (apart[cut - 1], apart[cut])
        guard before.count == 2, after.count == 2, (before + after).allSatisfy({ $0.isASCII && $0.isNumber })
        else { return false }
        if let century = Int(before), (10...21).contains(century), after.last != "0" { return false }
        return together == Array(apart[..<(cut - 1)]) + [before + after] + Array(apart[(cut + 1)...])
    }

    /// Whether a tidied piece leaves a double quotation open that the next one closes, so the cut falls inside the quoted words.
    static func quotationRunsAcross(_ head: String, into tail: String) -> Bool {
        !head.filter { $0 == "\"" }.count.isMultiple(of: 2) && tail.contains("\"")
    }

    /// The most words either side of a cut that one spoken number, time or address is read from.
    static let longestSpokenUnit = 8

    /// The most words either side of a cut that a spoken tag is read from: "open", a slash, the element, its attributes and "slash close".
    static let longestSpokenTag = 19

    /// The most words before a cut that a spoken web address or path is read from, host and path together.
    static let longestSpokenAddress = 16

    /// The words before a cut that a unit ending at it is read from: a web address or path reaches back past its host.
    private static func unitWords(of words: [String], inMarkup: Bool = false) -> ArraySlice<String> {
        if inMarkup { return words.suffix(longestSpokenTag) }
        let near = words.suffix(longestSpokenUnit)
        let inAddress = near.contains { ["dot", "slash"].contains(WordShape($0).key) }
        return inAddress ? words.suffix(longestSpokenAddress) : near
    }

    /// The destination's piece passes that read several words as one unit, the ones a cut can split.
    private static let unitReaders: Set<PassID> = [
        .spokenPunctuation, .numberForms, .spokenCasing, .markdownContinuation,
    ]

    /// Attaches standalone spoken marks to adjacent words across piece boundaries.
    private static func joiningSpokenMarksAcrossSeams(_ pieces: [String]) -> [String] {
        guard pieces.count > 1 else { return pieces }
        var joined = pieces
        for index in joined.indices {
            let words = WordTokens.words(joined[index], .display)
            guard !words.isEmpty else { continue }
            if let leading = spokenMark(at: words, fromStart: true), leading.opening,
                words.count == leading.words.count,
                let following = joined[(index + 1)...].indices.first(where: {
                    !WordTokens.tokens(joined[$0], .display).isEmpty
                })
            {
                let nextWords = WordTokens.words(joined[following], .display)
                if let first = nextWords.first {
                    let rest = nextWords.dropFirst().joined(separator: " ")
                    joined[following] = leading.symbol + first + (rest.isEmpty ? "" : " " + rest)
                    joined[index] = ""
                }
            }
            guard let trailing = spokenMark(at: words, fromStart: false), !trailing.opening,
                words.count == trailing.words.count,
                !isMentionedSpokenMark(preceding: joined[..<index])
            else { continue }
            guard
                let previous = joined[..<index].indices.reversed().first(where: {
                    !WordTokens.tokens(joined[$0], .display).isEmpty
                })
            else { continue }
            joined[previous] = WordShape.marked(joined[previous], with: trailing.symbol)
            joined[index] = ""
        }
        return joined
    }

    /// Reads a mark name the pause cut from the word it follows by cleaning both pieces as one, so the cleaner's own judgement decides.
    private static func recleaningMarksAcrossSeams(_ pieces: [String]) -> [String] {
        var joined = pieces
        let worded = joined.indices.filter { !joined[$0].allSatisfy(\.isWhitespace) }
        for (previous, next) in zip(worded, worded.dropFirst()) {
            guard let (head, tail) = recleaned(joined[previous], before: joined[next]) else { continue }
            joined[previous] = head
            joined[next] = tail
        }
        return joined
    }

    /// Lays out a bullet said inside a piece when the next piece opens on one, as a bullet said beside it in one piece is.
    private static func layingOutBulletsAcrossSeams(
        _ pieces: [String], under formatter: DestinationFormatter
    ) -> [String] {
        var joined = pieces
        let worded = joined.indices.filter { !joined[$0].allSatisfy(\.isWhitespace) }
        for (previous, next) in zip(worded, worded.dropFirst()) {
            joined[previous] = bulletsLaidOut(joined[previous], before: joined[next], under: formatter)
        }
        return joined
    }

    /// The piece read by the layout pass with the next piece's opening bullet said after it, cut back to the piece's own words.
    private static func bulletsLaidOut(
        _ head: String, before next: String, under formatter: DestinationFormatter
    ) -> String {
        let opening = Draft(keepingLineBreaks: next)
        let mark = opening.words.first?.text.drop(while: \.isNewline)
        guard let mark, opening.words.count > 1, opening.words[0].isListMark,
            let command = SpokenCommands.layout.first(where: {
                $0.requiresLists && $0.text.drop(while: \.isNewline) == mark
            })
        else { return head }
        let piece = Draft(keepingLineBreaks: head)
        var spoken = piece
        spoken.words += (command.words + [opening.words[1].text]).map { Draft.Word($0, evidence: .unknown) }
        let read = LayoutWordsPass(layout: formatter.layout, readsWholeText: false).apply(spoken)
        let own = Draft(words: Array(read.words.prefix(piece.words.count)))
        let marks = { (draft: Draft) in draft.presentIndices.filter { draft.words[$0].isListMark }.count }
        // Only a bullet the corroboration lays out is taken; any other reading leaves the piece as cleaned.
        guard read.words[piece.words.count].isListMark, marks(own) > marks(piece) else { return head }
        return own.text
    }

    /// The two pieces with a mark name at the seam written as its mark, when the spoken-punctuation pass changes only that name.
    private static func recleaned(_ head: String, before tail: String) -> (String, String)? {
        let headTokens = WordTokens.tokens(head, .display)
        let tailTokens = WordTokens.tokens(tail, .display)
        let headWords = headTokens.map(\.text)
        let tailWords = tailTokens.map(\.text)
        for mark in SpokenCommands.marks
        where !mark.placement.attachesAfter && ![.joining, .standalone].contains(mark.placement) {
            for fromHead in 0..<mark.words.count {
                let fromTail = mark.words.count - fromHead
                // A piece that is only the name is `joiningSpokenMarksAcrossSeams`'s to read.
                guard headWords.count > fromHead, tailWords.count >= fromTail,
                    fromHead > 0 || tailWords.count > fromTail,
                    (headWords.suffix(fromHead) + tailWords.prefix(fromTail)).map({
                        WordShape($0).key
                    })
                        == mark.words
                else { continue }
                let window = headWords + tailWords
                let cleaned = WordTokens.words(
                    SpokenPunctuationPass().apply(Draft(text: window.joined(separator: " "))).text, .display)
                let marked = headWords.count - fromHead - 1
                guard cleaned.count == window.count - mark.words.count,
                    cleaned[..<marked] == window[..<marked],
                    cleaned[(marked + 1)...] == window[(marked + 1 + mark.words.count)...],
                    cleaned[marked] != window[marked]
                else { return nil }
                let rest =
                    fromTail < tailWords.count ? String(tail[tailTokens[fromTail].range.lowerBound...]) : ""
                return (String(head[..<headTokens[marked].range.lowerBound]) + cleaned[marked], rest)
            }
        }
        return nil
    }

    /// Whether the next piece opens with a mark name the words before it introduce, so the name is the sentence's object.
    private static func namesMentionedMark(after text: String, in next: String) -> Bool {
        let words = WordTokens.words(next, .display)
        guard spokenMark(at: words, fromStart: true) != nil else { return false }
        return isMentionedSpokenMark(preceding: [text])
    }

    /// Keeps a spoken mark as words when a nearby determiner introduces its name.
    private static func isMentionedSpokenMark(preceding pieces: ArraySlice<String>) -> Bool {
        let prior = pieces.flatMap {
            WordTokens.words($0, .display).map { WordShape($0).key }
        }
        guard let previous = prior.last else { return false }
        if QuestionShape.determiners.contains(previous) { return true }
        if let lastSentenceEnd = prior.lastIndex(where: { [".", "?", "!"].contains($0) }) {
            return lastSentenceEnd == prior.index(before: prior.endIndex)
        }
        return previous == "word" && ["the", "a", "this", "that"].contains(prior.dropLast().last ?? "")
    }

    /// The words after the last spoken stop that ends a sentence, or every word when none is said.
    private static func lastSentence(of words: [String]) -> ArraySlice<String> {
        let end = words.indices.last { endsSentence(words, at: $0) }
        return end.map { words[($0 + 1)...] } ?? words[...]
    }

    /// The words up to the first spoken stop that ends a sentence, or every word when none is said.
    private static func firstSentence(of words: [String]) -> ArraySlice<String> {
        let end = words.indices.first { endsSentence(words, at: $0) }
        return end.map { words[...$0] } ?? words[...]
    }

    /// Whether the word at `end` closes a spoken stop, question mark or exclamation mark, read over the longest mark name.
    private static func endsSentence(_ words: [String], at end: Int) -> Bool {
        guard words.indices.contains(end) else { return false }
        let window = Array(words[max(0, end - longestMarkName + 1)...end])
        guard let mark = spokenMark(at: window, fromStart: false) else { return false }
        return !mark.opening && [".", "?", "!"].contains(mark.symbol)
    }

    /// The most words a spoken mark's name is said in.
    private static let longestMarkName = SpokenCommands.marks.map(\.words.count).max() ?? 1

    /// Finds a spoken mark from the shared registry at the start or end of a piece.
    private static func spokenMark(
        at words: [String], fromStart: Bool
    ) -> (words: [String], symbol: String, opening: Bool)? {
        for mark in SpokenCommands.marks
        where ![.joining, .standalone].contains(mark.placement) && words.count >= mark.words.count {
            let candidate = fromStart ? words.prefix(mark.words.count) : words.suffix(mark.words.count)
            if candidate.map({ WordShape($0).key }) == mark.words {
                return (mark.words, mark.text, mark.placement.attachesAfter)
            }
        }
        return nil
    }

    /// Lowers a sentence starter while leaving unrecognized proper nouns intact.
    private static func lowercasedOpening(_ text: String, in context: String) -> String {
        guard let start = text.firstIndex(where: { !$0.isWhitespace }),
            let first = text[start...].first
        else { return text }
        let end = text[start...].firstIndex(where: \.isWhitespace) ?? text.endIndex
        guard
            first.isUppercase,
            let lowercased = FirstWordPass.lowercasedAtRunOnSeam(String(text[start..<end]), in: context),
            lowercaseAtRunOnSeam.contains(WordShape(String(text[start..<end])).key)
        else { return text }
        return text.replacingCharacters(in: start..<end, with: lowercased)
    }

    private static let lowercaseAtRunOnSeam = FunctionWords.runOnSeamLowers

    /// The words that open a noun phrase, as the mention guard reads them, without the relatives "which" and "whose".
    private static let determiners = MentionGuard.determiners.subtracting(["which", "whose"])

    /// Completes a spoken scale amount with the smaller currency amount the next piece adds with "and".
    private static func joiningAmountsAcrossSeams(
        _ pieces: [String], heard: [String], grouping: DigitGrouping
    ) -> [String] {
        guard pieces.count > 1, heard.count == pieces.count else { return pieces }
        var joined = pieces
        for index in 0..<(joined.count - 1) {
            let following = WordTokens.words(joined[index + 1], .display)
            guard let last = WordTokens.words(joined[index], .display).last,
                following.count == 2, WordShape(following[0]).key == "and",
                let leadingValue = integer(last),
                let amount = currencyAmount(following[1]),
                let scale = closingScale(of: heard[index]),
                leadingValue.isMultiple(of: scale), amount.value < scale
            else { continue }
            let (sum, overflow) = leadingValue.addingReportingOverflow(amount.value)
            guard !overflow else { continue }
            let replacement = amount.symbol + NumberWords.render(sum, grouping: grouping, isAmount: true)
            let prefix = String(joined[index].dropLast(last.count))
            joined[index] = prefix + replacement
            joined[index + 1] = ""
        }
        return joined
    }

    /// The scale word, such as hundred or thousand, that a piece was heard to end on.
    private static func closingScale(of heard: String) -> Int? {
        guard let last = WordTokens.words(heard, .display).last else { return nil }
        return NumberWords.scales[WordShape(last).key]
    }

    /// Reads a grouped or ungrouped nonnegative integer.
    private static func integer(_ text: String) -> Int? {
        let digits = text.replacingOccurrences(of: ",", with: "")
        guard !digits.isEmpty, digits.allSatisfy(\.isNumber) else { return nil }
        return Int(digits)
    }

    /// Reads the currency symbol and integer value from a cleaned amount.
    private static func currencyAmount(_ text: String) -> (symbol: String, value: Int)? {
        guard let symbol = text.first, "$€£₹".contains(symbol),
            let value = integer(String(text.dropFirst()))
        else { return nil }
        return (String(symbol), value)
    }

    // MARK: The stop at a seam

    /// Whether the words across a seam show the sentence carried on, which is the one reason not to end it there.
    static func sentenceRunsOn(_ text: String, into next: String, stopWritten: Bool = false) -> Bool {
        SentenceBoundaryEvidence.sentenceRunsOn(text, into: next, stopWritten: stopWritten)
            || trailingTriggerDiscardsWords(in: text, before: next)
            || namesMentionedMark(after: text, in: next)
    }

    /// The longest digit group or letter run a speaker says in one breath, as in a phone number's "555" or a code's "AB".
    static let longestSpokenGroup = 6

    /// Whether the seam falls inside a spoken group, with scale-word evidence required after a stop.
    private static func groupRunsAcross(
        _ text: String, into next: String, previousWasHeardEndingOnScale: Bool = false
    ) -> Bool {
        guard let last = WordTokens.words(text, .display).last.map(WordShape.init),
            let first = WordTokens.words(next, .display).first.map(WordShape.init)
        else { return false }
        let noSentenceStop = last.suffix.isEmpty
        if numberTakesUnit(last, first) { return true }
        return (noSentenceStop || (last.suffix == "." && previousWasHeardEndingOnScale))
            && first.prefix.isEmpty && isSpokenGroup(last.core)
            && isSpokenGroup(first.core)
    }

    /// Whether a numeral ends a piece and the next opens on what it counts, "10" | "dollars" or "30" | "degrees": one phrase.
    private static func numberTakesUnit(_ last: WordShape, _ first: WordShape) -> Bool {
        guard first.prefix.isEmpty, last.suffix.isEmpty || last.suffix == ".", integer(last.core) != nil
        else { return false }
        return NumberFormsPass.seamUnits.contains(first.key) || Quantities.isMinorUnit(first.key)
            || isCountedNoun(first.key, after: last.core)
    }

    /// Whether the tagger reads the word as a plural noun straight after the numeral, as in "30 degrees".
    private static func isCountedNoun(_ word: String, after numeral: String) -> Bool {
        let words = [numeral, word]
        return LexicalClass.tag(ofWordAt: 1, in: words) == .noun
            && LexicalClass.lemma(ofWordAt: 1, in: words).map { $0.lowercased() != word } ?? false
    }

    /// Whether the recogniser ended a piece it heard with a stop of its own.
    private static func heardStopEnding(heard: String) -> Bool {
        heard.trimmingCharacters(in: .whitespacesAndNewlines).last == "."
    }

    /// Whether the recognizer heard the preceding piece end on a number scale word.
    private static func heardScaleEnding(_ heard: [String], at index: Int) -> Bool {
        heard.indices.contains(index) && closingScale(of: heard[index]) != nil
    }

    /// A rendered digit group, or a run of capital letters said one at a time, no longer than `longestSpokenGroup`.
    private static func isSpokenGroup(_ core: String) -> Bool {
        guard core.count <= longestSpokenGroup else { return false }
        if core.allSatisfy(\.isASCII) && core.allSatisfy(\.isNumber) { return !core.isEmpty }
        // A digit word, as in "two two four four", is a one-digit group.
        if let digit = NumberWords.value(of: core.lowercased()), (0...9).contains(digit) { return true }
        return core.count > 1 && core.allSatisfy { $0.isASCII && $0.isUppercase }
    }

    /// The cleaned pieces as one text: a spoken list, a paragraph at a topic, a restatement across the seam, else a space.
    static func laidOut(
        _ pieces: [String], under formatter: DestinationFormatter, steps: CleaningSteps = .default,
        pauses: [Duration] = []
    ) -> String {
        var draft = Draft(words: [])
        var starts: [Int] = []
        // The pause before each piece, by the word it opens; a piece tidied to nothing hands its pause on.
        var pauseBefore: [Int: Duration] = [:]
        var owed = Duration.zero
        for (index, text) in pieces.enumerated() {
            var piece = Draft(keepingLineBreaks: text)
            owed += pauses.indices.contains(index) ? pauses[index] : .zero
            guard !piece.words.isEmpty else { continue }
            // A mark already in a piece was laid out, and its words checked, before the pieces came together.
            for position in piece.words.indices where piece.words[position].isLayoutMark {
                piece.words[position].breakEvidence = .carried
            }
            pauseBefore[draft.words.count] = owed
            owed = .zero
            var leadingBreaks = String(text.prefix(while: \.isNewline))
            // A later piece's bullet is written without a break, as the head of its own text; the joined text needs one.
            if leadingBreaks.isEmpty, !draft.words.isEmpty, piece.words[0].isListMark { leadingBreaks = "\n" }
            if !leadingBreaks.isEmpty {
                if piece.words[0].isListMark {
                    piece.words[0].text = leadingBreaks + piece.words[0].text
                    if piece.words.count > 1 {
                        piece.words[1].text = WordShape.capitalised(piece.words[1].text)
                    }
                } else {
                    var carried = Draft.Word(
                        text: leadingBreaks, heard: "", evidence: .unknown, state: .inserted(by: id))
                    carried.breakEvidence = .carried
                    piece.words.insert(carried, at: 0)
                }
            }
            starts.append(draft.words.count)
            draft.words += piece.words
        }
        guard !starts.isEmpty else { return draft.text }

        var marks: [Int: String] = [:]
        var evidence: [Int: BreakEvidence] = [:]
        var absorbed: Set<Int> = []
        for opening in starts.indices.dropFirst() {
            let live = draft.presentIndices
            guard let position = livePosition(of: starts[opening], in: live), position >= 2,
                isLineCommand(at: position - 2, in: draft)
            else { continue }
            draft.replace(at: live[position - 2], with: "\n", by: id)
            draft.words[live[position - 2]].breakEvidence = .spokenCommand
            draft.remove(at: live[position - 1], by: id)
            absorbed.insert(opening)
        }
        layoutCommands(&draft, at: starts, under: formatter)

        var live = draft.presentIndices
        for opening in starts.indices.dropFirst()
        where steps.runs(.selfCorrection) && restate(&draft, at: starts[opening], in: &live) {
            absorbed.insert(opening)
        }
        let items = layOutLists(&draft, at: starts, under: formatter, steps: steps)
        for (opening, mark) in items.marks {
            marks[opening] = mark
            evidence[opening] = .ordinalEnumeration
        }
        let swallowed = Set(absorbed.map { starts[$0] })
        let breaking = starts.dropFirst().compactMap { pauseBefore[$0] }.filter { $0 > .zero }
        let openings = sentenceOpenings(in: draft, starts: starts)
        let counted = ordinalsBefore(openings, in: draft, starts: starts)
        for opening in openings.dropFirst() {
            guard paragraphs(formatter), !swallowed.contains(opening),
                !items.openings.contains(opening), !insideBracket(before: opening, in: draft)
            else { continue }
            if let topic = topicEvidence(
                draft, at: opening, starts: starts, afterPause: starts.contains(opening), counted: counted)
            {
                evidence[opening] = topic
            } else if endsSubject(
                before: opening, in: draft, pause: pauseBefore[opening], among: breaking)
            {
                evidence[opening] = .longPause(pauseBefore[opening] ?? .zero)
            } else {
                continue
            }
            marks[opening] = "\n\n"
        }
        for (index, mark) in marks.sorted(by: { $0.key > $1.key }) {
            draft.insert(mark, at: index, by: id)
            draft.words[index].breakEvidence = evidence[index]
        }
        return StructureVerifier.verified(
            draft, breaksPer100Words: formatter.inferredBreaksPer100Words, by: id
        ).draft.text
    }

    /// Lists a series and the items counted across pieces, giving the pieces that open an item and the marks still to write.
    private static func layOutLists(
        _ draft: inout Draft, at starts: [Int], under formatter: DestinationFormatter, steps: CleaningSteps
    ) -> (openings: Set<Int>, marks: [Int: String]) {
        guard formatter.layout.contains(.lists) else { return ([], [:]) }
        if steps.runs(.layoutWords) { LayoutWordsPass.layOutCopulaSeries(&draft) }
        let items = listItems(in: draft, starts: starts)
        var marks: [Int: String] = [:]
        for item in items {
            if let mark = itemise(&draft, item, starts: starts) { marks[item.opening] = mark }
        }
        if let last = items.last, last.bodyEnd < draft.words.count { marks[last.bodyEnd] = "\n\n" }
        return (Set(items.map(\.opening)), marks)
    }

    /// Turns an explicit layout phrase at a noninitial piece boundary into its mark.
    private static func layoutCommands(
        _ draft: inout Draft, at starts: [Int], under formatter: DestinationFormatter
    ) {
        let commands: [(words: [String], mark: String, requiresLists: Bool)] = SpokenCommands.layout.map {
            ($0.words, $0.text, $0.requiresLists)
        }
        for opening in starts.indices.dropFirst() {
            let start = starts[opening]
            let end = opening + 1 < starts.count ? starts[opening + 1] : draft.words.count
            let live = draft.presentIndices
            guard let position = livePosition(of: start, in: live) else { continue }
            // The command may begin in the piece before and end here: `heads` of its words close that piece.
            var found: (command: (words: [String], mark: String, requiresLists: Bool), heads: Int)?
            for heads in 0...(commands.map(\.words.count).max() ?? 0) where found == nil {
                found = commands.first(where: { command in
                    (!command.requiresLists || formatter.layout.contains(.lists))
                        && (command.requiresLists || formatter.layout.contains(.paragraphs)
                            || formatter.layout.contains(.preserveNewlines))
                        && heads <= command.words.count
                        && commandMatches(
                            command.words, heads: heads, at: position, live: live, draft: draft,
                            pieceStart: starts[opening - 1], end: end)
                }).map { ($0, heads) }
            }
            guard let found else { continue }
            let last = position + found.command.words.count - found.heads
            let body = live[last]
            if body < end {
                let shape = draft.shape(at: body)
                draft.replace(
                    at: body, with: shape.replacingCore(with: WordShape.capitalised(shape.core)), by: id)
            }
            let first = position - found.heads
            // A command the cut split leaves the sentence before it unended, so it is ended as a seam ends it.
            if found.heads > 0, first > 0, live[first - 1] >= starts[opening - 1] {
                draft.replace(
                    at: live[first - 1], with: WordShape.finished(draft.words[live[first - 1]].text),
                    by: id)
            }
            draft.replace(
                at: live[first], with: draft.nestedMark(found.command.mark, before: live[first]), by: id)
            draft.words[live[first]].breakEvidence = .spokenCommand
            for index in live[(first + 1)..<last] {
                draft.remove(at: index, by: id)
            }
        }
    }

    /// Whether `words` are said across a seam: the last `heads` of them end the piece before, the rest open the piece at `position`.
    private static func commandMatches(
        _ words: [String], heads: Int, at position: Int, live: [Int], draft: Draft, pieceStart: Int, end: Int
    ) -> Bool {
        let first = position - heads
        let last = position + words.count - heads
        guard first >= 0, last < live.count, heads == 0 || live[first] >= pieceStart,
            words.count == heads || live[last - 1] < end,
            zip(words, live[first..<last]).allSatisfy({ $0 == draft.shape(at: $1).key })
        else { return false }
        return heads == 0 || !MentionGuard.namesLayout(at: first, spanning: words.count, in: draft)
    }

    /// Whether this place wants a blank line between topics at all.
    private static func paragraphs(_ formatter: DestinationFormatter) -> Bool {
        formatter.layout.contains(.paragraphs) && !formatter.layout.contains(.singleLine)
    }

    // MARK: Restatements across the seam

    /// Drops the tail the speaker replaced when a piece restates it, saying whether it did; `live` follows the drop.
    private static func restate(_ draft: inout Draft, at word: Int, in live: inout [Int]) -> Bool {
        guard let position = livePosition(of: word, in: live), position > 0 else { return false }
        // The stop the piece before was given ends a sentence the speaker never did, so the match reaches through it.
        let last = live[position - 1]
        let stopped = draft.words[last].text
        draft.words[last].text = WordShape.withoutTrailingStop(stopped)
        guard let discarded = discarded(at: position, in: live, of: draft) else {
            draft.words[last].text = stopped
            return false
        }
        for index in live[discarded] { draft.remove(at: index, by: id) }
        live = draft.presentIndices
        return true
    }

    /// The half the piece opening at `position` takes back, trigger included, or nil when the halves do not match.
    private static func discarded(at position: Int, in live: [Int], of draft: Draft) -> Range<Int>? {
        let trigger = Restatement.triggerRun(at: position, in: live, of: draft)
        if trigger > 0, position + trigger < live.count,
            let start = Restatement.discardedStart(
                before: position, after: position + trigger, in: live, of: draft,
                asksForLayout: LayoutWordsPass.asksForLayout)
        {
            return start..<(position + trigger)
        }
        if let tail = trailingTriggerStart(before: position, in: live, of: draft), position < live.count,
            let start = Restatement.discardedStart(
                before: tail, after: position, in: live, of: draft,
                asksForLayout: LayoutWordsPass.asksForLayout)
        {
            return start..<position
        }
        return correctionAcrossSeam(at: position, in: live, of: draft)
    }

    /// The most words a run of correction triggers ("no actually make that") is read from.
    private static let longestTriggerRun = 6

    /// How far past a seam a trigger may start and still take back words from before it.
    private static let farthestTriggerAfterSeam = 12

    /// The words a correction takes back when the seam falls inside them or inside its trigger, or nil when none does.
    private static func correctionAcrossSeam(at position: Int, in live: [Int], of draft: Draft) -> Range<Int>?
    {
        for trigger in max(1, position - longestTriggerRun + 1)...(position + farthestTriggerAfterSeam)
        where trigger != position {
            let length = Restatement.triggerRun(at: trigger, in: live, of: draft)
            guard length > 0, trigger + length > position, trigger + length < live.count,
                let start = Restatement.discardedStart(
                    before: trigger, after: trigger + length, in: live, of: draft,
                    asksForLayout: LayoutWordsPass.asksForLayout),
                start < position
            else { continue }
            return start..<(trigger + length)
        }
        return nil
    }

    /// Finds the longest correction trigger run that ends exactly at the seam, so "no actually make that" is read whole.
    private static func trailingTriggerStart(before position: Int, in live: [Int], of draft: Draft) -> Int? {
        for start in max(0, position - longestTriggerRun)..<position {
            let length = Restatement.triggerRun(at: start, in: live, of: draft)
            if length > 0, start + length == position { return start }
        }
        return nil
    }

    /// Whether a trigger at the end of this piece matches the opening words of the next one as a correction.
    private static func trailingTriggerDiscardsWords(in text: String, before next: String) -> Bool {
        let draft = Draft(text: text + " " + next)
        let live = draft.presentIndices
        let boundary = Draft(text: text).presentIndices.count
        guard boundary > 0, boundary < live.count,
            let trigger = trailingTriggerStart(before: boundary, in: live, of: draft),
            Restatement.discardedStart(
                before: trigger, after: boundary, in: live, of: draft,
                asksForLayout: LayoutWordsPass.asksForLayout) != nil
        else { return false }
        return true
    }

    // MARK: Lists from spoken sequence words

    private struct ListItem {
        let opening: Int
        let sequenceLength: Int
        let bodyEnd: Int
    }

    private struct BoundaryCandidate {
        let position: Int
        let opening: Int
        let length: Int
        let value: Int
        let kind: SequenceKind
    }

    /// The spans that are the items of one spoken list, read over the joined message so that where pieces were cut never decides it.
    private static func listItems(in draft: Draft, starts: [Int]) -> [ListItem] {
        let live = draft.presentIndices
        let openings = sentenceOpenings(in: draft, starts: starts)
        let counted = ordinalsBefore(openings, in: draft, starts: starts)
        var candidates: [BoundaryCandidate] = []
        for opening in openings {
            guard let found = sequence(draft, live, at: opening, starts: starts, counted: counted),
                let position = livePosition(of: opening, in: live),
                // A pause inside "number one" makes "one" an opening, but it is the marker already read.
                candidates.last.map({ position >= $0.position + $0.length }) ?? true
            else { continue }
            candidates.append(
                BoundaryCandidate(
                    position: position, opening: opening, length: found.length,
                    value: found.value, kind: found.kind))
        }
        guard let head = candidates.firstIndex(where: { $0.value == 1 }), candidates.count - head >= 2
        else { return [] }
        let kind = candidates[head].kind
        let run = Array(candidates[head...])
        for (offset, candidate) in run.enumerated() {
            let nextPosition = offset + 1 < run.count ? run[offset + 1].position : live.count
            guard candidate.kind == kind, candidate.value == offset + 1,
                hasClauseBody(
                    draft, live, from: candidate.position + candidate.length, to: nextPosition)
            else { return [] }
        }
        return run.enumerated().map { offset, candidate in
            let end =
                offset + 1 < run.count
                ? run[offset + 1].opening
                : trailingSentenceStart(in: draft, starts: starts, after: candidate.opening)
                    ?? draft.words.count
            return ListItem(
                opening: candidate.opening, sequenceLength: candidate.length, bodyEnd: end)
        }
    }

    /// The words that open a sentence: the message's first, each piece's first, and each after a sentence end.
    private static func sentenceOpenings(in draft: Draft, starts: [Int]) -> [Int] {
        let live = draft.presentIndices
        let pieceStarts = Set(starts)
        return live.indices.filter { position in
            position == live.startIndex || pieceStarts.contains(live[position])
                || Abbreviations.endsSentence(
                    draft.words[live[position - 1]].text, followedBy: draft.words[live[position]].text)
        }.map { live[$0] }
    }

    /// A later sentence after a complete item starts the closing paragraph; lowercase continuations stay in the item.
    private static func trailingSentenceStart(in draft: Draft, starts: [Int], after opening: Int) -> Int? {
        guard let piece = starts.lastIndex(where: { $0 <= opening }) else { return nil }
        let live = draft.presentIndices
        for index in (piece + 1)..<starts.count {
            let previous = starts[index] - 1
            guard livePosition(of: previous, in: live) != nil,
                draft.shape(at: previous).endsSentence,
                let first = live.first(where: { $0 >= starts[index] }),
                let character = draft.shape(at: first).core.first, character.isUppercase
            else { continue }
            return starts[index]
        }
        return nil
    }

    /// Whether words after a sequence marker form a clause before the next marker.
    private static func hasClauseBody(_ draft: Draft, _ live: [Int], from start: Int, to end: Int) -> Bool {
        let body = live[start..<end]
        guard body.count >= 2, let first = body.first else { return false }
        return !Self.determiners.contains(draft.shape(at: first).key)
    }

    /// Takes the sequence word off an item, capitalises what is left of it and drops its full stop, answering its mark.
    private static func itemise(_ draft: inout Draft, _ listItem: ListItem, starts: [Int]) -> String? {
        let live = draft.presentIndices
        let opening = listItem.opening
        guard let position = livePosition(of: opening, in: live) else { return nil }
        let length = listItem.sequenceLength
        for index in live[position..<position + length] { draft.remove(at: index, by: id) }
        let end = listItem.bodyEnd
        let body = draft.presentIndices.filter { $0 >= opening && $0 < end }
        guard let head = body.first, let tail = body.last else { return nil }
        draft.replace(at: head, with: WordShape.capitalised(draft.words[head].text), by: id)
        draft.replace(at: tail, with: WordShape.withoutTrailingStop(draft.words[tail].text), by: id)
        // A stop at a seam the item's next words continue in lower case is the pause's, not the speaker's.
        for (word, next) in zip(body, body.dropFirst())
        where word != tail && starts.contains(next)
            && draft.shape(at: word).endsSentence && draft.shape(at: next).core.first?.isLowercase == true
        {
            draft.replace(at: word, with: WordShape.withoutTrailingStop(draft.words[word].text), by: id)
        }
        return draft.presentIndices.first == head ? Draft.bullet : "\n" + Draft.bullet
    }

    /// The sequence word a piece opens with — "first", "two", "number three", "point four" — and how many words it took.
    private static func sequence(
        _ draft: Draft, _ live: [Int], at word: Int, starts: [Int], counted: [Int: Set<Int>]
    ) -> (value: Int, kind: SequenceKind, length: Int)? {
        // A mark already laid out is no spoken sequence word.
        guard let position = livePosition(of: word, in: live), !draft.words[word].isLayoutMark else {
            return nil
        }
        var length = 0
        if position + 1 < live.count, Self.prefixes.contains(draft.shape(at: live[position]).key) {
            length = 1
        }
        guard position + length < live.count else { return nil }
        let prefix = length == 0 ? nil : draft.shape(at: live[position]).key
        let head = draft.shape(at: live[position + length])
        if let value = Self.ordinals[head.key] {
            guard
                prefix != nil || head.endsClause
                    || opensClauseAfterPause(at: position, in: draft, live, starts: starts)
                    || counted[word]?.contains(value - 1) == true
            else { return nil }
            return (value, .ordinal, length + 1)
        }
        // A bare cardinal counts the words after it as readily as it announces an item — "one bug is still open" — so it needs the announcing word or the mark the speaker set it off with.
        guard length > 0 || head.endsClause else { return nil }
        // A point-number needs a clause mark to distinguish a list item from a decimal.
        guard prefix != "point" || head.endsClause else { return nil }
        if let value = Self.cardinals[head.key] { return (value, .cardinal, length + 1) }
        return nil
    }

    // MARK: Paragraphs between topics

    /// What shows a sentence opens a new topic: a later ordinal item anywhere, or, after a pause, a phrase a speaker moves on with; nil when nothing does.
    private static func topicEvidence(
        _ draft: Draft, at word: Int, starts: [Int], afterPause: Bool, counted: [Int: Set<Int>]
    ) -> BreakEvidence? {
        let live = draft.presentIndices
        guard let position = livePosition(of: word, in: live) else { return nil }
        let ordinalPosition: Int
        if Self.ordinals[draft.shape(at: live[position]).key] != nil {
            ordinalPosition = position
        } else if position + 1 < live.count,
            Self.prefixes.contains(draft.shape(at: live[position]).key),
            Self.ordinals[draft.shape(at: live[position + 1]).key] != nil
        {
            ordinalPosition = position + 1
        } else {
            ordinalPosition = -1
        }
        // An ordinal opens a topic only when its mark or an earlier item shows a sequence.
        if ordinalPosition >= 0, ordinalPosition + 1 < live.count,
            Self.ordinals[draft.shape(at: live[ordinalPosition]).key] != 1,
            let value = Self.ordinals[draft.shape(at: live[ordinalPosition]).key],
            (ordinalPosition != position || draft.shape(at: live[ordinalPosition]).endsClause
                || counted[word]?.contains(value - 1) == true)
        {
            return .ordinalEnumeration
        }
        let cued =
            afterPause
            && Self.topics.contains { phrase in
                position + phrase.count <= live.count
                    && zip(phrase, live[position..<position + phrase.count]).allSatisfy {
                        $0 == draft.shape(at: $1).key
                    }
            }
        return cued ? .topicCue : nil
    }

    /// Whether a bracket opened before the word is still open there, so no paragraph may break it.
    private static func insideBracket(before word: Int, in draft: Draft) -> Bool {
        let text = draft.presentIndices.filter { $0 < word }.map { draft.words[$0].text }.joined()
        // A close with nothing open before it, as a piece that starts mid-bracket has, closes nothing.
        let depth = text.reduce(0) { depth, character in
            "([{".contains(character) ? depth + 1 : ")]}".contains(character) ? max(0, depth - 1) : depth
        }
        return depth > 0
    }

    /// The shortest pause that sets a new subject apart.
    private static let subjectPause = Duration.milliseconds(1500)

    /// The multiple of the speaker's usual pause that a subject's pause must reach once there are enough pauses to know it.
    private static let subjectPauseMultiple = 1.5

    /// How many pauses it takes to know the speaker's usual one.
    private static let pausesToKnowUsual = 3

    /// Whether a sentence ends and a pause well past the usual one follows, which sets a new subject apart.
    private static func endsSubject(
        before word: Int, in draft: Draft, pause: Duration?, among pauses: [Duration]
    ) -> Bool {
        guard let pause, pause >= subjectPause else { return false }
        let live = draft.presentIndices
        guard let position = livePosition(of: word, in: live), position > 0,
            draft.shape(at: live[position - 1]).endsSentence
        else { return false }
        guard pauses.count >= pausesToKnowUsual else { return true }
        let usual = pauses.sorted()[pauses.count / 2]
        return pause >= usual * subjectPauseMultiple
    }

    /// Whether a bare ordinal opens a piece and a clause after it: "first we fix the build", where "first place" names a rank.
    private static func opensClauseAfterPause(
        at position: Int, in draft: Draft, _ live: [Int], starts: [Int]
    ) -> Bool {
        guard starts.contains(live[position]), position + 1 < live.count else { return false }
        return QuestionShape.newSubjects.contains(draft.shape(at: live[position + 1]).key)
    }

    /// The ordinal items the openings before each opening establish, read in one pass so no opening rereads the message.
    private static func ordinalsBefore(_ openings: [Int], in draft: Draft, starts: [Int]) -> [Int: Set<Int>] {
        let live = draft.presentIndices
        var seen = Set<Int>()
        var before: [Int: Set<Int>] = [:]
        for opening in openings {
            before[opening] = seen
            guard let position = livePosition(of: opening, in: live) else { continue }
            let prefix = Self.prefixes.contains(draft.shape(at: opening).key)
            let ordinal = prefix && position + 1 < live.count ? live[position + 1] : opening
            guard let prior = Self.ordinals[draft.shape(at: ordinal).key] else { continue }
            if prior == 1 {
                guard
                    prefix || draft.shape(at: ordinal).endsClause
                        || opensClauseAfterPause(at: position, in: draft, live, starts: starts)
                else { continue }
                seen = [1]
            } else if seen.contains(prior - 1) {
                seen.insert(prior)
            }
        }
        return before
    }

    // MARK: The words this reads

    /// Whether a sequence is counted in ordinals or in cardinals; one dictation's list never mixes them.
    private enum SequenceKind: Equatable { case ordinal, cardinal }

    /// Words that may stand before the number of an item, as in "number one" and "point two".
    private static let prefixes = MeaningPreservationGuard.listPrefixes

    private static let ordinals: [String: Int] = [
        "first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7,
        "eighth": 8, "ninth": 9, "tenth": 10,
        "1st": 1, "2nd": 2, "3rd": 3, "4th": 4, "5th": 5, "6th": 6, "7th": 7,
        "8th": 8, "9th": 9, "10th": 10,
    ]

    private static let cardinals: [String: Int] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8,
        "nine": 9, "ten": 10, "1": 1, "2": 2, "3": 3, "4": 4, "5": 5, "6": 6, "7": 7, "8": 8,
        "9": 9, "10": 10,
    ]

    /// The phrases a speaker opens a new topic with after a pause.
    private static let topics: [[String]] = [
        ["okay", "so"], ["ok", "so"], ["another", "thing"], ["one", "more", "thing"],
        ["moving", "on"], ["also"], ["next"], ["finally"], ["anyway"], ["additionally"],
        ["furthermore"], ["lastly"],
    ]
}

extension DictationCorrection {
    /// The same correction, indexing words `offset` further into a longer sentence.
    fileprivate func shifted(by offset: Int) -> Self {
        Self(
            heard: heard, wrote: wrote,
            wordRange: (wordRange.lowerBound + offset)..<(wordRange.upperBound + offset),
            entryID: entryID, reason: reason, heardConfidence: heardConfidence, evidence: evidence)
    }
}

extension String {
    /// How many words were spoken, counted the way the corrections' ranges count them.
    var spokenWordCount: Int { split(whereSeparator: \.isWhitespace).count }
}
