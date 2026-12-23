import NaturalLanguage
public import UttrflowCore

/// Turns a punctuation mark said by name into the mark, and a spoken email address into the address, when used rather than mentioned.
public struct SpokenPunctuationPass: PieceCleaningPass {
    public static let id: PassID = .spokenPunctuation
    public static let laws: Set<PassLaw> = [.idempotent, .latinOnly]
    public static let orderIndependentWith: Set<PassID> = [.caretEcho]
    let destination: Destination
    /// Where the caret stands, which decides whether a query editor holds a statement.
    let region: CaretStructure.Region
    /// Whether the screen alone makes every spoken dash an option marker: a place options are typed, outside a comment.
    let isCommandLine: Bool
    /// What the field holds without a word announcing it: addresses in a recipient or Email field, paths at a command line.
    let expected: SpokenAddress.Expectation
    /// The silence that ends a sentence for the person speaking; a full stop's name set apart by it on both sides is the mark.
    let sentencePause: Duration

    /// The particles after which "dash" and "hyphen" are the verbs they also are: "dash off a note".
    static let particles: Set<String> = [
        "off", "out", "over", "up", "down", "back", "away", "through", "in", "to", "into", "across",
    ]

    /// Names that are everyday nouns too, so a mid-sentence one is a mark only on positive evidence. See `Docs/cleanup.md`.
    package static let ordinaryNames: Set<[String]> = [["comma"], ["colon"], ["dash"]]

    /// Quotation names that are everyday words too: an opening is a mark only with its closing later in the sentence, a closing only inside an open quotation.
    static let partneredNames: Set<[String]> = [["quote"], ["unquote"]]

    /// A spoken closing, or a self-closing quotation name, indexed by the mark it pairs with.
    struct ClosingCandidate {
        let wordIndex: Int
        let words: [String]
        /// Whether this is an opening name that closes its own quotation, which pairs only with the same name.
        let reopens: Bool
    }

    typealias ClosingIndex = [Character: [ClosingCandidate]]

    public init(
        destination: Destination = .plain, fieldRole: FieldRole = .unknown,
        region: CaretStructure.Region = .unrecognised, pauses: PauseLength = .usual,
        mode: AdapterMode = .auto
    ) {
        self.destination = destination
        self.region = region
        self.sentencePause = PauseStopPass.sentencePause(for: pauses)
        // The flag rows name where options are typed; the one notation rule rules out a comment or prose body there.
        let screen = NotationEvidence.applicability(destination: destination, region: region, mode: mode)
        self.isCommandLine =
            SpokenCommands.flags.contains { $0.isEnabled(in: destination) }
            && screen != .ruledOut(by: .caretInProse) && screen != .ruledOut(by: .proseByChoice)
        self.expected = SpokenAddress.Expectation()
            .union(fieldRole == .recipient || fieldRole == .email ? .addresses : [])
            .union(destination == .terminal ? .paths : [])
    }

    public func apply(_ draft: Draft) -> Draft {
        var draft = draft
        markLeadIns(in: &draft)
        var live = draft.presentIndices
        let repeated = repeatedNames(in: live, of: draft)
        let closings = closingIndex(in: live, of: draft)
        var names: Set<Int> = []
        let literal = literalDashes(in: live, of: draft, names: &names)
        let pairs = dashPairs(in: live, of: draft, literal: literal, repeated: repeated)
        var position = 0
        // The brackets written so far and not yet closed, innermost last.
        var openBrackets: [Character] = []
        // The end of the sentence `position` sits in, kept until a write changes the words; nil once stale.
        var sentenceEnd: Int?
        // The quotes opened and not yet closed, innermost last, each with the name that opened it.
        var openQuotes: [(mark: String, name: [String])] = []
        // Where the sentence ends that an opening quote name was kept as words in, so its closing name is kept too.
        var keptOpeningUntil = -1
        while position < live.count {
            let countBeforeMutation = live.count
            if replaceLongFlag(at: position, literal: literal, in: &live, of: &draft) {
                Self.adjustSentenceEnd(
                    &sentenceEnd, oldCount: countBeforeMutation, newCount: live.count, at: position,
                    endsSentence: WordShape(draft.words[live[position]].text).endsSentence)
                continue
            }
            let literalHyphens = literal.contains(live[position])
            if literalHyphens, !names.contains(live[position]),
                replaceShortFlag(at: position, in: &live, of: &draft)
            {
                Self.adjustSentenceEnd(
                    &sentenceEnd, oldCount: countBeforeMutation, newCount: live.count, at: position,
                    endsSentence: draft.shape(at: live[position]).endsSentence)
                position += 1
                continue
            }
            if let next = replaceSymbolicMode(at: position, in: &live, of: &draft) {
                sentenceEnd = nil
                position = next
                continue
            }
            if sentenceEnd.map({ position >= $0 }) ?? true {
                sentenceEnd = draft.sentenceEnd(from: position, in: live)
            }
            if let end = sentenceEnd,
                let address = SpokenAddress.read(
                    at: position, before: end, in: live, of: draft, expecting: expected)
            {
                let countBeforeWrite = live.count
                write(address, at: position, in: &live, of: &draft)
                Self.adjustSentenceEnd(
                    &sentenceEnd, oldCount: countBeforeWrite, newCount: live.count, at: position,
                    endsSentence: draft.shape(at: live[position]).endsSentence)
                position += 1
                continue
            }
            if let echoed = echoedName(at: position, in: live, of: draft) {
                for index in live[position..<(position + echoed)] { draft.remove(at: index, by: Self.id) }
                live.removeSubrange(position..<(position + echoed))
                Self.adjustSentenceEnd(
                    &sentenceEnd, oldCount: countBeforeMutation, newCount: live.count, at: position,
                    endsSentence: false)
                continue
            }
            let said = SpokenCommands.marks.first {
                $0.isEnabled(in: destination) && draft.spells($0.words, at: position, in: live)
            }
            guard
                let said,
                case let closesOwn = closesOwnQuotation(said, opened: openQuotes.last?.name),
                case let found = closesOwn ? said.asClosing : said,
                case let paired = found.words == ["dash"] ? pairs[live[position]] : nil,
                paired ?? true,
                !Self.closesAKeptOpening(
                    found, quoting: !openQuotes.isEmpty, at: position, until: keptOpeningUntil),
                paired != nil
                    || isUsed(
                        found, at: position, in: live, of: draft, repeated: repeated,
                        commandArgument: literalHyphens
                            && isCommandArgument(at: position, in: live, of: draft)),
                isPaired(
                    found, at: position, in: live, of: draft, open: openBrackets,
                    quoting: !openQuotes.isEmpty, sentenceEnd: sentenceEnd ?? live.count,
                    closings: closings),
                isPlaced(
                    found.text, before: position + found.words.count, spanning: found.words.count,
                    in: live, of: draft),
                case let written = Self.quote(found, inside: openQuotes.map(\.mark))
                    ?? mark(found.text, literalHyphens: literalHyphens),
                case let keepsName = Self.quotesAsVerb(found, at: position, in: live, of: draft),
                attach(
                    written, kind: found.placement, at: position, spanning: found.words.count,
                    in: &live, of: &draft, keepingName: keepsName)
            else {
                // A name kept as words is kept whole, so no shorter name inside it is read on its own.
                if let said, said.placement == .opening, !SpokenCommands.isBracket(said.text),
                    openQuotes.isEmpty
                {
                    keptOpeningUntil = sentenceEnd ?? live.count
                }
                position += said?.words.count ?? 1
                continue
            }
            // A name kept as the verb stays in place, so reading goes on after it.
            if keepsName { position += found.words.count }
            if found.placement == .opening, !SpokenCommands.isBracket(found.text) {
                openQuotes.append((written, found.words))
            }
            if found.placement == .closing, !SpokenCommands.isBracket(found.text) { _ = openQuotes.popLast() }
            track(found.text, in: &openBrackets)
            Self.adjustSentenceEnd(
                &sentenceEnd, oldCount: countBeforeMutation, newCount: live.count, at: position,
                endsSentence: WordShape(written).endsSentence)
        }
        return draft
    }

    /// Whether a quote's closing name follows an opening name kept as words, so it names the mark too.
    static func closesAKeptOpening(
        _ command: SpokenCommand, quoting: Bool, at position: Int, until end: Int
    ) -> Bool {
        command.placement == .closing && !SpokenCommands.isBracket(command.text) && !quoting && position < end
    }

    /// Whether an opening name said again closes the innermost quotation it opened, where its row says it does.
    func closesOwnQuotation(_ row: SpokenCommand, opened name: [String]?) -> Bool {
        row.placement == .opening && row.words == name && row.closesItself(in: destination)
    }

    /// Keeps a cached sentence boundary valid when a write shrinks `live` in place, instead of rescanning to the sentence end.
    static func adjustSentenceEnd(
        _ sentenceEnd: inout Int?, oldCount: Int, newCount: Int, at position: Int, endsSentence: Bool
    ) {
        guard let end = sentenceEnd else { return }
        guard !endsSentence else {
            sentenceEnd = nil
            return
        }
        let removed = oldCount - newCount
        if removed > 0, end > position { sentenceEnd = end - removed }
    }

    /// The quote a quotation mark writes: a double quote opened inside a double quote is single, and a close matches the quote still open.
    static func quote(_ found: SpokenCommand, inside open: [String]) -> String? {
        guard !SpokenCommands.isBracket(found.text) else { return nil }
        return switch found.placement {
        case .opening: open.last == "\"" && found.text == "\"" ? "'" : found.text
        case .closing: open.last ?? found.text
        case .trailing, .joining, .standalone, .leading: nil
        }
    }

    /// Writes a lead-in row's mark onto its last word when more of the same clause follows it.
    func markLeadIns(in draft: inout Draft) {
        let live = draft.presentIndices
        for row in SpokenCommands.leadIns where row.isEnabled(in: destination) {
            for position in live.indices where position + row.words.count < live.count {
                let last = live[position + row.words.count - 1]
                guard draft.spells(row.words, at: position, in: live),
                    !draft.shape(at: last).endsClause,
                    !draft.words[live[position + row.words.count]].isLayoutMark,
                    !MentionGuard.isMentioned(
                        at: position, spanning: row.words.count, in: live, of: draft,
                        reach: MentionGuard.phraseReach)
                else { continue }
                let marked = WordShape.marked(draft.words[last].text, with: row.text)
                draft.replace(at: last, with: marked, by: Self.id)
            }
        }
    }

    /// Whether a mark name is used rather than mentioned, said as the verb, or said without evidence of a seam.
    func isUsed(
        _ found: SpokenCommand, at position: Int, in live: [Int], of draft: Draft, repeated: Set<Int>,
        commandArgument: Bool = false
    ) -> Bool {
        // A bracket or a list comma in a dictated statement is part of its syntax, whatever word follows it.
        if isStatementSyntax(found, in: live, of: draft) { return true }
        // A name joined by a dash after a program is typed, whatever word begins it: "my dash container".
        if commandArgument { return !isVerb(found.words, at: position, in: live, of: draft) }
        return !MentionGuard.isMentioned(
            at: position, spanning: found.words.count, in: live, of: draft,
            reach: MentionGuard.phraseReach, kind: found.placement)
            && !isVerb(found.words, at: position, in: live, of: draft)
            && isEvidenced(found.words, at: position, in: live, of: draft, repeated: repeated)
    }

    /// Whether a bracket or a comma is said inside a statement in a query editor, which reads them as notation and never as words.
    func isStatementSyntax(_ found: SpokenCommand, in live: [Int], of draft: Draft) -> Bool {
        guard destination == .sqlEditor,
            SpokenCommands.isBracket(found.text) || Self.seamNames.contains(found.words)
        else { return false }
        let words = live.map { CodeEditorCommandsPass.bare(draft.words[$0].text) }.filter { !$0.isEmpty }
        return NotationEvidence.isQueryStatement(words: words, destination: destination, region: region)
    }

    /// Whether the dash at `position` joins the parts of an argument typed after a program's name, which is never prose.
    func isCommandArgument(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard destination == .terminal, position > 1, position + 1 < live.count,
            draft.shape(at: live[position]).key == "dash",
            MentionGuard.determiners.contains(draft.shape(at: live[position - 1]).key),
            draft.shape(at: live[position - 1]).suffix.isEmpty,
            !isFunctionWordEvidence(draft.shape(at: live[position + 1]).key)
        else { return false }
        return TechnicalLexicon.isProgram(draft.shape(at: live[0]).key, in: .terminal)
    }

    /// Decides a sentence's two prose dashes around words as one, by word index: marks when either is used and both may stand there.
    func dashPairs(
        in live: [Int], of draft: Draft, literal: Set<Int>, repeated: Set<Int>
    ) -> [Int: Bool] {
        guard let row = SpokenCommands.marks.first(where: { $0.words == ["dash"] }) else { return [:] }
        var decided: [Int: Bool] = [:]
        var start = 0
        while start < live.count {
            let end = draft.sentenceEnd(from: start, in: live)
            let dashes = (start..<end).filter {
                draft.shape(at: live[$0]).key == "dash" && !literal.contains(live[$0])
            }
            if dashes.count == 2, dashes[1] - dashes[0] > 1 {
                let fits = dashes.allSatisfy {
                    !isVerb(row.words, at: $0, in: live, of: draft)
                        && !Self.sitsBetweenNumbers(at: $0, in: live, of: draft)
                        && isPlaced(row.text, before: $0 + 1, spanning: 1, in: live, of: draft)
                }
                let used = dashes.contains { isUsed(row, at: $0, in: live, of: draft, repeated: repeated) }
                for position in dashes { decided[live[position]] = fits && used }
            }
            start = max(end, start + 1)
        }
        return decided
    }

    /// Whether the word at `position` has a number on both sides, which makes it a range, a date or a code, never an aside.
    static func sitsBetweenNumbers(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard position > 0, position + 1 < live.count else { return false }
        let isNumber = { (key: String) in
            NumberWords.isNumber(key) || key.first?.isNumber == true
        }
        return isNumber(draft.shape(at: live[position - 1]).key)
            && isNumber(draft.shape(at: live[position + 1]).key)
    }

    /// Writes the address over the first of its words and drops the rest, which spelled it.
    func write(
        _ address: SpokenAddress, at position: Int, in live: inout [Int], of draft: inout Draft
    ) {
        let after = position + address.length
        draft.replace(at: live[position], with: address.text, by: Self.id)
        for index in live[(position + 1)..<after] { draft.remove(at: index, by: Self.id) }
        live.removeSubrange((position + 1)..<after)
    }

}
