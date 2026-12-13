import NaturalLanguage
public import UttrflowCore

/// Turns a punctuation mark said by name into the mark, and a spoken email address into the address, when used rather than mentioned.
public struct SpokenPunctuationPass: PieceCleaningPass {
    public static let id: PassID = .spokenPunctuation
    public static let laws: Set<PassLaw> = [.idempotent, .latinOnly]
    public static let orderIndependentWith: Set<PassID> = [.caretEcho]
    private let destination: Destination
    /// Where the caret stands, which decides whether a query editor holds a statement.
    private let region: CaretStructure.Region
    /// Whether the screen alone makes every spoken dash an option marker: a place options are typed, outside a comment.
    private let isCommandLine: Bool
    /// What the field holds without a word announcing it: addresses in a recipient or Email field, paths at a command line.
    private let expected: SpokenAddress.Expectation
    /// The silence that ends a sentence for the person speaking; a full stop's name set apart by it on both sides is the mark.
    private let sentencePause: Duration

    /// The particles after which "dash" and "hyphen" are the verbs they also are: "dash off a note".
    static let particles: Set<String> = [
        "off", "out", "over", "up", "down", "back", "away", "through", "in", "to", "into", "across",
    ]

    /// Names that are everyday nouns too, so a mid-sentence one is a mark only on positive evidence. See `Docs/cleanup.md`.
    package static let ordinaryNames: Set<[String]> = [["comma"], ["colon"], ["dash"]]

    /// Quotation names that are everyday words too: an opening is a mark only with its closing later in the sentence, a closing only inside an open quotation.
    static let partneredNames: Set<[String]> = [["quote"], ["unquote"]]

    /// A spoken closing, or a self-closing quotation name, indexed by the mark it pairs with.
    private struct ClosingCandidate {
        let wordIndex: Int
        let words: [String]
        /// Whether this is an opening name that closes its own quotation, which pairs only with the same name.
        let reopens: Bool
    }

    private typealias ClosingIndex = [Character: [ClosingCandidate]]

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
    private static func closesAKeptOpening(
        _ command: SpokenCommand, quoting: Bool, at position: Int, until end: Int
    ) -> Bool {
        command.placement == .closing && !SpokenCommands.isBracket(command.text) && !quoting && position < end
    }

    /// Whether an opening name said again closes the innermost quotation it opened, where its row says it does.
    private func closesOwnQuotation(_ row: SpokenCommand, opened name: [String]?) -> Bool {
        row.placement == .opening && row.words == name && row.closesItself(in: destination)
    }

    /// Keeps a cached sentence boundary valid when a write shrinks `live` in place, instead of rescanning to the sentence end.
    private static func adjustSentenceEnd(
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
    private func markLeadIns(in draft: inout Draft) {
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
    private func isUsed(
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
    private func isStatementSyntax(_ found: SpokenCommand, in live: [Int], of draft: Draft) -> Bool {
        guard destination == .sqlEditor,
            SpokenCommands.isBracket(found.text) || Self.seamNames.contains(found.words)
        else { return false }
        let words = live.map { CodeEditorCommandsPass.bare(draft.words[$0].text) }.filter { !$0.isEmpty }
        return NotationEvidence.isQueryStatement(words: words, destination: destination, region: region)
    }

    /// Whether the dash at `position` joins the parts of an argument typed after a program's name, which is never prose.
    private func isCommandArgument(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard destination == .terminal, position > 1, position + 1 < live.count,
            draft.shape(at: live[position]).key == "dash",
            MentionGuard.determiners.contains(draft.shape(at: live[position - 1]).key),
            draft.shape(at: live[position - 1]).suffix.isEmpty,
            !isFunctionWordEvidence(draft.shape(at: live[position + 1]).key)
        else { return false }
        return TechnicalLexicon.isProgram(draft.shape(at: live[0]).key, in: .terminal)
    }

    /// Decides a sentence's two prose dashes around words as one, by word index: marks when either is used and both may stand there.
    private func dashPairs(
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
    private static func sitsBetweenNumbers(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard position > 0, position + 1 < live.count else { return false }
        let isNumber = { (key: String) in
            NumberWords.isNumber(key) || key.first?.isNumber == true
        }
        return isNumber(draft.shape(at: live[position - 1]).key)
            && isNumber(draft.shape(at: live[position + 1]).key)
    }

    /// A spoken bracket, or a partnered name, is a mark only as half of a pair around words: an opening needs its closing later in the sentence, a bracket closing needs its opening.
    private func isPaired(
        _ command: SpokenCommand, at position: Int, in live: [Int], of draft: Draft, open: [Character],
        quoting: Bool, sentenceEnd: Int, closings: ClosingIndex
    ) -> Bool {
        let partnered = Self.partneredNames.contains(command.words)
        // A partnered name is an everyday word too, so after a determiner it is named even inside a quotation: "the quote".
        if partnered, command.placement == .closing {
            let named =
                position > 0 && MentionGuard.determiners.contains(draft.shape(at: live[position - 1]).key)
            return quoting && !named
        }
        guard SpokenCommands.isBracket(command.text) || partnered, let bracket = command.text.first
        else { return true }
        if let opener = WordShape.bracketOpeners[bracket] { return open.last == opener }
        // The closing must leave at least one word between it and the opening, and start no later than the word after the sentence end.
        let firstPossible = position + command.words.count + 1
        let lastPossible = min(sentenceEnd, live.count - 1)
        guard firstPossible <= lastPossible else { return false }
        let candidates = closings[bracket, default: []]
        var low = Self.firstIndex(in: candidates, notBelow: live[firstPossible]) { $0.wordIndex }
        while low < candidates.count, candidates[low].wordIndex <= live[lastPossible] {
            let candidate = candidates[low]
            low += 1
            guard !candidate.reopens || candidate.words == command.words else { continue }
            let window = live[firstPossible...lastPossible]
            let at = firstPossible + Self.firstIndex(in: window, notBelow: candidate.wordIndex) { $0 }
            if at <= lastPossible, live[at] == candidate.wordIndex,
                draft.spells(candidate.words, at: at, in: live)
            {
                return true
            }
        }
        return false
    }

    /// The offset of the first element of a sorted collection that is not below `value`.
    private static func firstIndex<C: RandomAccessCollection>(
        in sorted: C, notBelow value: Int, by key: (C.Element) -> Int
    ) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let middle = low + (high - low) / 2
            if key(sorted[sorted.index(sorted.startIndex, offsetBy: middle)]) < value {
                low = middle + 1
            } else {
                high = middle
            }
        }
        return low
    }

    /// Indexes every spoken closing, and every opening name that closes itself here, once, so each opening finds its pair by binary search.
    private func closingIndex(in live: [Int], of draft: Draft) -> ClosingIndex {
        let reopening = SpokenCommands.marks.filter {
            $0.placement == .opening && $0.closesItself(in: destination)
        }
        let rows = SpokenCommands.closings + reopening
        var result: ClosingIndex = [:]
        for position in live.indices {
            for command in rows where draft.spells(command.words, at: position, in: live) {
                guard let mark = command.text.first else { continue }
                let key = WordShape.bracketOpeners[mark] ?? mark
                result[key, default: []].append(
                    ClosingCandidate(
                        wordIndex: live[position], words: command.words,
                        reopens: command.placement == .opening))
            }
        }
        return result
    }

    /// Records a bracket the pass wrote: an opening is pushed, a closing pops its opening.
    private func track(_ mark: String, in open: inout [Character]) {
        guard SpokenCommands.isBracket(mark), let bracket = mark.first else { return }
        if WordShape.bracketOpeners[bracket] != nil { open.removeLast() } else { open.append(bracket) }
    }

    private func mark(_ value: String, literalHyphens: Bool) -> String {
        literalHyphens && value == "\u{2014}" ? "-" : value
    }

    /// The lexicon's programs, whose name starts a command so every dash after it is an option, filed under each word that can open the name.
    private static let commands: [String: [(term: TechnicalTerm, written: Bool, spoken: [[String]])]] = {
        var opening: [String: [(term: TechnicalTerm, written: Bool, spoken: [[String]])]] = [:]
        for term in TechnicalLexicon.terms where term.category == .command {
            let phrases = term.spoken.map { $0.split(separator: " ").map(String.init) }
            let written = term.id.lowercased()
            let openers = [written] + phrases.compactMap(\.first)
            for key in Set(openers) {
                opening[key, default: []].append(
                    (term, key == written, phrases.filter { $0.first == key }))
            }
        }
        return opening
    }()

    /// Whether a program the lexicon knows is named at `position`, by its written form or a spoken one.
    private func namesCommand(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        // Only a name opening on this word can match, so the rest are not read word by word.
        let key = draft.shape(at: live[position]).key
        return (Self.commands[key] ?? []).contains { entry in
            entry.term.applies(in: destination)
                && (entry.written || entry.spoken.contains { draft.spells($0, at: position, in: live) })
        }
    }

    /// Nouns that introduce a name, so only dashes joining the name said right after them are literal.
    static let nameCues: Set<String> = ["branch", "command", "terminal"]

    /// Words that may stand between a name cue and its name: "the branch is fix dash login".
    static let nameLinks: Set<String> = ["is", "called", "named"]

    /// The word indices of spoken dashes that belong to a command or a name rather than to prose.
    private func literalDashes(in live: [Int], of draft: Draft, names: inout Set<Int>) -> Set<Int> {
        let dashes = live.filter { draft.shape(at: $0).key == "dash" }
        if isCommandLine { return Set(dashes) }
        var literal: Set<Int> = []
        var inCommand = false
        var position = 0
        while position < live.count {
            let shape = draft.shape(at: live[position])
            // A long option marker before a word that can name the option opens one, as a program's name does.
            if let row = longOption(at: position, in: live, of: draft),
                !draft.shape(at: live[position + row.words.count - 1]).endsClause,
                takesOption(at: position + row.words.count, in: live, of: draft)
            {
                inCommand = true
            }
            if inCommand && shape.key == "dash" { literal.insert(live[position]) }
            // A dash and one letter before a port pair is the option that maps it, whatever the sentence holds before.
            if shape.key == "dash", isOptionLetterBeforePortPair(at: position + 1, in: live, of: draft) {
                literal.insert(live[position])
            }
            if namesCommand(at: position, in: live, of: draft) { inCommand = true }
            if Self.nameCues.contains(shape.key) && !shape.endsSentence {
                var joins: Set<Int> = []
                position = nameDashes(after: position, in: live, of: draft, into: &joins)
                literal.formUnion(joins)
                if !inCommand { names.formUnion(joins) }
                continue
            }
            if shape.endsSentence { inCommand = false }
            position += 1
        }
        return literal
    }

    /// Whether the word at `position` is one letter said straight before a valid port pair: "p eight zero eight zero colon eighty".
    private func isOptionLetterBeforePortPair(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard position + 1 < live.count else { return false }
        let shape = draft.shape(at: live[position])
        return shape.key.count == 1 && shape.key.allSatisfy(\.isLetter) && shape.suffix.isEmpty
            && SpokenAddress.startsPortPair(at: position + 1, in: live, of: draft)
    }

    /// Collects the dashes chaining the name after a name cue and returns the position of its last word.
    private func nameDashes(
        after cue: Int, in live: [Int], of draft: Draft, into literal: inout Set<Int>
    ) -> Int {
        var position = cue + 1
        if position < live.count && Self.nameLinks.contains(draft.shape(at: live[position]).key) {
            position += 1
        }
        guard position < live.count, draft.shape(at: live[position]).key != "dash" else { return cue + 1 }
        while position + 2 < live.count, !draft.shape(at: live[position]).endsSentence,
            draft.shape(at: live[position + 1]).key == "dash",
            draft.shape(at: live[position + 2]).key != "dash"
        {
            literal.insert(live[position + 1])
            position += 2
        }
        return position
    }

    /// The long option marker said at `position`, unless a determiner before it and a function word after it make it a noun.
    private func longOption(at position: Int, in live: [Int], of draft: Draft) -> SpokenCommand? {
        guard
            let row = SpokenCommands.flags.first(where: { row in
                row.words.count > 1 && position + row.words.count < live.count
                    && draft.spells(row.words, at: position, in: live)
            })
        else { return nil }
        let determined =
            position > 0 && FunctionWords.determiners.contains(draft.shape(at: live[position - 1]).key)
        return determined && !takesOption(at: position + row.words.count, in: live, of: draft) ? nil : row
    }

    /// Whether the word after a long option marker can name the option: a function word opens a seam instead.
    private func takesOption(at next: Int, in live: [Int], of draft: Draft) -> Bool {
        !isFunctionWordEvidence(draft.shape(at: live[next]).key)
    }

    /// Turns a long option marker said in a command into the option.
    private func replaceLongFlag(
        at position: Int, literal: Set<Int>, in live: inout [Int], of draft: inout Draft
    ) -> Bool {
        guard let row = longOption(at: position, in: live, of: draft),
            literal.contains(live[position + row.words.count - 1])
        else { return false }
        let length = row.words.count
        let value = live[position + length]
        var (option, end) = optionSegments(from: position + length, literal: literal, in: live, of: draft)
        let joinsDevelopmentSuffix =
            option == "save" && end + 1 < live.count && draft.shape(at: live[end + 1]).key == "dev"
        if joinsDevelopmentSuffix {
            option += "-dev"
            end += 1
        }
        draft.replace(at: value, with: row.text + option, by: Self.id)
        for index in live[position..<(position + length)] + live[(position + length + 1)..<(end + 1)] {
            draft.remove(at: index, by: Self.id)
        }
        live.removeSubrange((position + length + 1)..<(end + 1))
        live.removeSubrange(position..<(position + length))
        return true
    }

    /// The option's name, one word or several joined by spoken literal dashes, and the position of its last word.
    private func optionSegments(
        from start: Int, literal: Set<Int>, in live: [Int], of draft: Draft
    ) -> (String, Int) {
        var option = draft.words[live[start]].text
        var end = start
        while end + 2 < live.count, !draft.shape(at: live[end]).endsClause,
            literal.contains(live[end + 1]),
            draft.shape(at: live[end + 2]).key != "dash",
            // A dash before spelled letters or a number opens the next short option (`--rm -p 80`), unless the name is only a negation (`--no-ff`).
            letterCluster(after: end + 1, in: live, of: draft) == nil
                || (end == start && Self.negations.contains(draft.shape(at: live[start]).key)),
            numericOption(after: end + 1, in: live, of: draft) == nil
        {
            option += "-" + draft.words[live[end + 2]].text
            end += 2
        }
        return (option, end)
    }

    /// Option name segments that negate the option named after them, so they never end a name.
    static let negations: Set<String> = ["no"]

    /// The spoken words that join the parts of a path or a name.
    private static let pathJoiners: Set<String> = ["slash", "dot", "underscore"]

    /// The most letters one spoken short-option cluster joins: `tar -xzvf` and a little more.
    static let clusterLimit = 6

    /// The most letters one option said as a single word may have at a shell prompt: `-configuration`.
    static let optionWordLimit = 16

    /// Whether every word before `position` names a program, at a shell prompt: only then is a hyphen between words not the name's own.
    private func followsOnlyPrograms(before position: Int, in live: [Int], of draft: Draft) -> Bool {
        destination == .terminal && position > 0
            && live[..<position].allSatisfy { Self.commands[draft.shape(at: $0).key] != nil }
    }

    /// The signs a symbolic permission mode is said with, and what each writes.
    private static let modeSigns: [String: String] = ["plus": "+", "minus": "-"]

    /// The letters that name whose permissions a mode changes, and those that name the permissions.
    private static let modeWho = "ugoa"
    private static let modePermissions = "rwxXst"

    /// Writes a symbolic mode said after chmod as one word: "u plus x" is `u+x` and "plus rwx" is `+rwx`; returns the position to go on from.
    private func replaceSymbolicMode(at position: Int, in live: inout [Int], of draft: inout Draft) -> Int? {
        guard destination == .terminal, position > 0, position + 1 < live.count,
            let sign = Self.modeSigns[draft.shape(at: live[position]).key],
            draft.shape(at: live[position]).prefix.isEmpty, draft.shape(at: live[position]).suffix.isEmpty
        else { return nil }
        // A mark on the command word or the subject is the speaker's, and a join would delete it.
        let unmarked = (0..<position).allSatisfy { index in
            let shape = draft.shape(at: live[index])
            return shape.prefix.isEmpty && shape.suffix.isEmpty
        }
        guard unmarked else { return nil }
        let before = (0..<position).map { draft.shape(at: live[$0]).key }
        let who = before.last.flatMap { word in
            word.count <= 4 && !word.isEmpty && word.allSatisfy(Self.modeWho.contains) ? word : nil
        }
        let command = who == nil ? before : before.dropLast()
        // chmod opens the line, alone or after sudo, and no mark or flag stands between it and the mode.
        guard command.last == "chmod", command.count <= 2, command.first == "chmod" || command.first == "sudo"
        else { return nil }
        var permissions = ""
        var next = position + 1
        while next < live.count, permissions.count < 4 {
            let shape = draft.shape(at: live[next])
            let word = shape.core
            guard shape.prefix.isEmpty, !word.isEmpty, word.count <= 3,
                word.allSatisfy(Self.modePermissions.contains)
            else { break }
            permissions += word
            next += 1
            if !shape.suffix.isEmpty { break }
        }
        guard !permissions.isEmpty else { return nil }
        let closing = draft.shape(at: live[next - 1]).suffix
        let token = (who ?? "") + sign + permissions + closing
        let head = who == nil ? position : position - 1
        draft.replace(at: live[head], with: token, by: Self.id)
        for index in live[(head + 1)..<next] { draft.remove(at: index, by: Self.id) }
        live.removeSubrange((head + 1)..<next)
        return head + 1
    }

    /// Writes a short option and its spelled letters or spoken number as one token: `ls -la`, `rm -rf`, `head -20`.
    private func replaceShortFlag(at position: Int, in live: inout [Int], of draft: inout Draft) -> Bool {
        guard position + 1 < live.count, position > 0,
            let row = SpokenCommands.flags.first(where: {
                $0.words.count == 1 && draft.spells($0.words, at: position, in: live)
            }),
            followsSubcommand(before: position, in: live, of: draft)
                || isOptionLetterBeforePortPair(at: position + 1, in: live, of: draft)
                || !MentionGuard.isMentioned(
                    at: position, spanning: 1, in: live, of: draft,
                    reach: MentionGuard.phraseReach, kind: .joining),
            let (option, length) =
                letterCluster(
                    after: position, in: live, of: draft,
                    wholeWord: followsOnlyPrograms(before: position, in: live, of: draft))
                ?? numericOption(after: position, in: live, of: draft)
        else { return false }
        // The option keeps the mark its last word carried, so a spoken stop or comma survives the join.
        let closing = draft.shape(at: live[position + length]).suffix
        draft.replace(at: live[position], with: row.text + option + closing, by: Self.id)
        for index in live[(position + 1)...(position + length)] { draft.remove(at: index, by: Self.id) }
        live.removeSubrange((position + 1)...(position + length))
        return true
    }

    /// Whether the word before `position` is a sub-command said right after a program, as "add" in "yarn add", and no function word such as "my" in "echo my dash of salt".
    private func followsSubcommand(before position: Int, in live: [Int], of draft: Draft) -> Bool {
        position > 1 && namesCommand(at: position - 2, in: live, of: draft)
            && !isFunctionWordEvidence(draft.shape(at: live[position - 1]).key)
    }

    /// The letters spelled after an option marker, each one spoken alone or after "capital", and how many words said them.
    private func letterCluster(
        after position: Int, in live: [Int], of draft: Draft, wholeWord allowsLongWord: Bool = false
    ) -> (String, Int)? {
        var letters = ""
        var next = position + 1
        while next < live.count, letters.count < Self.clusterLimit {
            let said = draft.shape(at: live[next])
            let capital = said.key == "capital" && said.suffix.isEmpty && next + 1 < live.count
            let shape = capital ? draft.shape(at: live[next + 1]) : said
            // A one-word option said whole, "dash la", is its own cluster and ends it.
            let wholeWord = letters.isEmpty && !capital
            let limit = wholeWord ? (allowsLongWord ? Self.optionWordLimit : 2) : 1
            guard shape.prefix.isEmpty, (1...limit).contains(shape.core.utf8.count),
                Self.isLatinLetters(shape.core)
            else { break }
            // A word of three letters or more is an option such as `-version` only when it is no function word and no number.
            if wholeWord, shape.core.utf8.count > 2,
                isFunctionWordEvidence(shape.key) || NumberWords.isNumber(shape.key)
            {
                break
            }
            // A letter that a slash, a dot or an underscore carries on starts a path or a name, not another option.
            let carried = next + (capital ? 2 : 1)
            if !letters.isEmpty, shape.suffix.isEmpty, carried < live.count,
                Self.pathJoiners.contains(draft.shape(at: live[carried]).key)
            {
                break
            }
            let letter = capital ? shape.core.uppercased() : shape.core
            // A "v" before a dotted number prefixes a version tag, `git tag -a v1.4.2`, not another flag letter.
            if !letters.isEmpty, !capital, shape.key == "v",
                Self.opensDottedNumber(at: next + 1, in: live, of: draft)
            {
                break
            }
            // A letter said again at once is a stammer, so joining it would write a word never said.
            if letters.hasSuffix(letter) { break }
            letters += letter
            next += capital ? 2 : 1
            if shape.core.utf8.count > 1 || !shape.suffix.isEmpty { break }
        }
        return letters.isEmpty ? nil : (letters, next - position - 1)
    }

    /// Whether the words from `position` say a number with a point in it, `one point four` or `1.4.2`.
    private static func opensDottedNumber(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard position < live.count else { return false }
        let first = draft.shape(at: live[position])
        if first.core.first?.isNumber == true, first.core.contains(".") { return true }
        guard NumberWords.isNumber(first.key), first.suffix.isEmpty, position + 1 < live.count
        else { return false }
        return draft.shape(at: live[position + 1]).key == "point"
    }

    /// A spoken or written whole number after an option marker, `head -20`, and how many words said it.
    private func numericOption(after position: Int, in live: [Int], of draft: Draft) -> (String, Int)? {
        let first = draft.shape(at: live[position + 1])
        if first.prefix.isEmpty, !first.core.isEmpty,
            first.core.unicodeScalars.allSatisfy({ (48...57).contains($0.value) })
        {
            return (first.core, 1)
        }
        // The number stops at the first word that closes a clause, so "dash twenty, then" reads twenty.
        let rest = live[(position + 1)...]
        let end = rest.firstIndex { draft.shape(at: $0).endsClause }.map { $0 + 1 } ?? rest.endIndex
        let said = rest[..<end]
        guard let read = NumberWords.cardinal(said.map { draft.shape(at: $0).key }[...]) else { return nil }
        return (String(read.value), read.count)
    }

    private static func isLatinLetters(_ word: String) -> Bool {
        word.unicodeScalars.allSatisfy { (65...90).contains($0.value) || (97...122).contains($0.value) }
    }

    /// Writes the address over the first of its words and drops the rest, which spelled it.
    private func write(
        _ address: SpokenAddress, at position: Int, in live: inout [Int], of draft: inout Draft
    ) {
        let after = position + address.length
        draft.replace(at: live[position], with: address.text, by: Self.id)
        for index in live[(position + 1)..<after] { draft.remove(at: index, by: Self.id) }
        live.removeSubrange((position + 1)..<after)
    }

    /// The marks said by name, filed under the word each name opens on and kept in file order, so a longer name is still tried first.
    private static let marksByOpening = Dictionary(
        grouping: SpokenCommands.marks.filter { !$0.words.isEmpty }, by: { $0.words[0] })

    /// How many words name a mark already written on the word before, as a model writes ", comma,"; nil when none does.
    private func echoedName(at position: Int, in live: [Int], of draft: Draft) -> Int? {
        guard position > 0,
            let found = Self.marksByOpening[draft.shape(at: live[position]).key]?
                .first(where: { draft.spells($0.words, at: position, in: live) }),
            !found.placement.attachesAfter, found.placement != .standalone,
            draft.shape(at: live[position - 1]).suffix.hasSuffix(found.text)
        else { return nil }
        // The name's own mark must be nothing or the same mark, so removing it loses nothing the model wrote.
        let own = draft.shape(at: live[position + found.words.count - 1]).suffix
        return own.isEmpty || own == found.text ? found.words.count : nil
    }

    /// Whether an ordinary name stands at a seam: it is sentence-final, follows punctuation, or has a continuation.
    private func isEvidenced(
        _ words: [String], at position: Int, in live: [Int], of draft: Draft, repeated: Set<Int>
    ) -> Bool {
        guard Self.ordinaryNames.contains(words) else { return true }
        let next = position + words.count
        if closes(at: next, in: live, of: draft) || repeated.contains(live[position]) { return true }
        // A stop's name that ends the text ends the sentence once written, so it is read as one already.
        if Self.namesFinalStop(at: next, in: live, of: draft) { return true }
        if position > 0 && draft.shape(at: live[position - 1]).endsClause { return true }
        if words == ["comma"], closesSalutation(at: position, in: live, of: draft) { return true }
        return next == live.count
            || next < live.count
                && (isFunctionWordEvidence(draft.shape(at: live[next]).key)
                    || closesAPhrase(words, at: position, in: live, of: draft))
    }

    /// Whether the rest of the text is a full stop's name.
    private static func namesFinalStop(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        SpokenCommands.marks.contains {
            $0.text == "." && position + $0.words.count == live.count
                && draft.spells($0.words, at: position, in: live)
        }
    }

    /// Names that stand between two phrases, where the noun "comma" or "colon" would instead be the object or modifier of the word before.
    static let seamNames: Set<[String]> = [["comma"], ["colon"]]

    /// Word classes after which the noun reading takes the name as an object or modifier: "has colon trouble", "from colon cancer", "and colon cancer".
    private static let nounTakers: Set<NLTag> = [.verb, .preposition, .adjective, .determiner, .conjunction]

    /// Whether a spoken comma or colon follows a word that closes a phrase, so it is not the object or modifier of that word and does not join the word after it into a compound.
    private func closesAPhrase(_ words: [String], at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard Self.seamNames.contains(words), position > 0 else { return false }
        var start = position
        while start > 0, !draft.shape(at: live[start - 1]).endsSentence { start -= 1 }
        let end = draft.sentenceEnd(from: position, in: live)
        let keys = live[start..<end].map { draft.shape(at: $0).key }
        let tags = LexicalClass.tags(ofWords: keys)
        let before = position - 1 - start
        let after = position + 1 - start
        // A lone first word that is a noun, and not the sentence's verb, is a heading, as in "Subject colon" and "Status colon blocked".
        let isHeading = before == 0 && tags[0] != .verb && Self.isNoun(keys[0])
        // A participle after the name joins it into a compound modifier, as in comma-separated, unless it ends a heading's line.
        if after < keys.count, tags[after] == .verb, Self.isParticiple(keys[after]),
            !(isHeading && after == keys.count - 1),
            LexicalClass.lemma(ofWordAt: after, in: keys).map({ $0 != keys[after] }) ?? false
        {
            return false
        }
        if isHeading { return true }
        guard let tag = tags[before] else { return true }
        // A sentence's first verb is an imperative, which takes the name as its object only when a noun follows it: "reduce comma usage".
        if before == 0, tag == .verb { return !(after < keys.count && tags[after] == .noun) }
        return !Self.nounTakers.contains(tag)
    }

    /// Whether a word is a noun after both "the" and "a", which a word read alone as an adjective or a verb can still be: "the subject", "a subject".
    private static func isNoun(_ word: String) -> Bool {
        ["the", "a"].allSatisfy { LexicalClass.tag(ofWordAt: 1, in: [$0, word]) == .noun }
    }

    /// Whether a word completes "it was", as a participle does and a plural or a present-tense verb does not: "separated", not "logins".
    private static func isParticiple(_ word: String) -> Bool {
        LexicalClass.tag(ofWordAt: 2, in: ["it", "was", word]) == .verb
    }

    private func isFunctionWordEvidence(_ word: String) -> Bool {
        FunctionWords.holds(word) || Self.isRomanisedHindiEvidence(word)
    }

    /// Whether a romanised Hindi word can follow an explicitly spoken mark: a conjunction, postposition or pronoun in `hindi-words.json`, in any listed spelling.
    static func isRomanisedHindiEvidence(_ word: String) -> Bool {
        guard let key = HindiWords.spellingKey(of: word) else { return false }
        return !HindiWords.classes(of: key).isDisjoint(with: [.conjunction, .postposition, .pronoun])
    }

    /// The word indices of ordinary names said more than once in one sentence, which is a list rather than a noun.
    private func repeatedNames(in live: [Int], of draft: Draft) -> Set<Int> {
        var sentence = 0
        var seen: [String: [Int]] = [:]
        for (position, index) in live.enumerated() {
            let shape = draft.shape(at: index)
            if Self.ordinaryNames.contains([shape.key])
                && !MentionGuard.isMentioned(
                    at: position, spanning: 1, in: live, of: draft, reach: MentionGuard.phraseReach)
            {
                seen["\(sentence) \(shape.key)", default: []].append(index)
            }
            if shape.endsSentence { sentence += 1 }
        }
        return Set(seen.values.filter { $0.count > 1 }.joined())
    }

    /// Whether "dash" or "hyphen" is the verb rather than the mark, told by the particle after it.
    private func isVerb(_ words: [String], at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard words == ["dash"] || words == ["hyphen"], position + 1 < live.count else { return false }
        return Self.particles.contains(draft.shape(at: live[position + 1]).key)
    }

    /// A full stop is used where the text closes or commas or pauses bracket its name; a hyphen or dash is used only where it does not.
    private func isPlaced(
        _ mark: String, before next: Int, spanning length: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        switch mark {
        case ".":
            return closes(at: next, in: live, of: draft)
                || isCommaBracketed(before: next, spanning: length, in: live, of: draft)
                || isPauseBracketed(before: next, spanning: length, in: live, of: draft)
                || opensDeterminerClause(at: next, in: live, of: draft)
                || isStoppedBeforeCapital(before: next, in: live, of: draft)
        case "-", "\u{2014}": return !closes(at: next, in: live, of: draft)
        default: return true
        }
    }

    /// A model brackets a dictated full stop with commas when it writes both the mark and its name.
    private func isCommaBracketed(
        before next: Int, spanning length: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        guard next < live.count, next > length else { return false }
        return draft.shape(at: live[next - length - 1]).suffix.hasSuffix(",")
            && draft.shape(at: live[next - 1]).suffix.hasSuffix(",")
    }

    /// A speaker sets a dictated full stop apart with a sentence-length silence on each side of its name.
    private func isPauseBracketed(
        before next: Int, spanning length: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        guard next < live.count, next > length,
            let before = draft.pause(before: live[next - length]), let after = draft.pause(before: live[next])
        else { return false }
        return before >= sentencePause && after >= sentencePause
    }

    /// Whether the recogniser stopped after the name and began the next sentence with a capital, which says the name closed its sentence.
    private func isStoppedBeforeCapital(before next: Int, in live: [Int], of draft: Draft) -> Bool {
        guard next > 0, next < live.count, draft.shape(at: live[next - 1]).suffix == "." else { return false }
        return draft.words[live[next]].text.first(where: \.isLetter)?.isUppercase ?? false
    }

    /// Whether a determiner-led clause starts at `next`, so a full stop before it is a sentence boundary.
    private func opensDeterminerClause(
        at next: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        guard next < live.count, next + 1 < live.count else { return false }
        let head = draft.shape(at: live[next]).key
        guard MentionGuard.determiners.contains(head) else { return false }
        return LexicalClass.tag(ofWordAt: next + 1, in: live.map { draft.shape(at: $0).key })
            .map { $0 == .noun || $0 == .verb } ?? false
    }

    /// Whether the text ends at `next`, or a layout word, a numbered list, a layout mark or a closing quote stands there.
    private func closes(at next: Int, in live: [Int], of draft: Draft) -> Bool {
        next == live.count || draft.words[live[next]].isLayoutMark
            || SpokenCommands.closings.contains { draft.spells($0.words, at: next, in: live) }
            || SpokenCommands.layout.contains { draft.spells($0.words, at: next, in: live) }
            || LayoutWordsPass.opensList(at: next, in: live, of: draft)
    }

    /// The word with the spoken mark on its end; a question mark and an exclamation mark, in either order, make a pair.
    private static func marked(_ text: String, with mark: String) -> String {
        // The character before the last one keeps an existing "?!" or "!?" from taking a third mark.
        guard mark == "?" || mark == "!", let last = text.last, "?!".contains(last), String(last) != mark,
            !"?!".contains(text.dropLast().last ?? " ")
        else { return WordShape.marked(text, with: mark) }
        return text + mark
    }

    /// Whether an opening quote's name follows its subject, "I quote" or "to quote", so the word is the verb and stays.
    private static func quotesAsVerb(
        _ command: SpokenCommand, at position: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        guard command.placement == .opening, command.words == ["quote"], position > 0 else { return false }
        let before = draft.shape(at: live[position - 1])
        guard !before.endsClause else { return false }
        if before.key == "to" { return true }
        // A pronoun that can be an object, or one a verb takes ("called it quote", "told you quote"), is no subject.
        guard QuestionShape.subjects.contains(before.key),
            !FunctionWords.imperativeObjects.contains(before.key)
        else { return false }
        guard position > 1, !draft.shape(at: live[position - 2]).endsClause else { return true }
        let words = live[(position - 2)...position].map { draft.shape(at: $0).key }
        return LexicalClass.tag(ofWordAt: 0, in: words) != .verb
    }

    /// Fixes the mark to its neighbour and drops the spoken name unless it is kept as a word, or refuses when the neighbour is missing.
    private func attach(
        _ mark: String, kind: SpokenMarkKind, at position: Int, spanning length: Int,
        in live: inout [Int], of draft: inout Draft, keepingName: Bool = false
    ) -> Bool {
        let after = position + length
        // An opening or leading mark needs the word it goes on after it, a standalone one a word on each side, every other the one before.
        let needsBefore = !kind.attachesAfter
        let needsAfter = kind.attachesAfter || kind == .standalone
        guard !needsBefore || position > 0, !needsAfter || after < live.count else { return false }
        if kind == .standalone {
            draft.replace(at: live[position], with: mark, by: Self.id)
            for index in live[(position + 1)..<after] { draft.remove(at: index, by: Self.id) }
            live.removeSubrange((position + 1)..<after)
            return true
        }
        if kind.attachesAfter {
            let following = draft.words[live[after]].text
            let balanced =
                mark == "\"" && following.hasSuffix("'")
                ? String(following.dropLast()) + mark : following
            draft.replace(at: live[after], with: mark + balanced, by: Self.id)
        } else if kind == .joining, mark.count == 1, let only = mark.first, !MarkSpacing.spacesJoin(only) {
            let joined = draft.words[live[position - 1]].text + mark + draft.words[live[after]].text
            draft.replace(at: live[position - 1], with: joined, by: Self.id)
            draft.remove(at: live[after], by: Self.id)
            live.remove(at: after)
        } else {
            let previous = live[position - 1]
            var before = draft.words[previous].text
            // A stop written after a closing quote's name ends the quotation inside it, in place of the comma set before the name.
            if kind == .closing, !SpokenCommands.isBracket(mark), !WordShape(before).endsSentence,
                let ending = WordShape(draft.words[live[after - 1]].text).suffix.last(where: {
                    ".?!".contains($0)
                })
            {
                before = WordShape.marked(before, with: String(ending))
            }
            // A spaced dash marks the pause the recogniser's comma marked, so it takes that comma's place; a said comma stays.
            if mark.count == 1, let only = mark.first, MarkSpacing.spacesJoin(only), before.hasSuffix(","),
                !draft.words[previous].edits.contains(where: { $0.by == Self.id })
            {
                before.removeLast()
            }
            let written = Self.marked(before, with: mark)
            draft.replace(at: previous, with: written, by: Self.id)
        }
        if keepingName { return true }
        // A mark written onto the name, as "at sign" writes onto "open paren", moves on rather than going with it.
        for index in live[position..<after] {
            draft.remove(at: index, by: Self.id, carryingOpeningMarks: true)
        }
        live.removeSubrange(position..<after)
        return true
    }
}
