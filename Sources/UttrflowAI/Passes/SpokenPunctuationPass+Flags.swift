// Spoken flags, options and symbolic modes of a command line.
import NaturalLanguage
import UttrflowCore

extension SpokenPunctuationPass {
    /// The lexicon's programs, whose name starts a command so every dash after it is an option, filed under each word that can open the name.
    static let commands: [String: [(term: TechnicalTerm, written: Bool, spoken: [[String]])]] = {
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
    func namesCommand(at position: Int, in live: [Int], of draft: Draft) -> Bool {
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
    func literalDashes(in live: [Int], of draft: Draft, names: inout Set<Int>) -> Set<Int> {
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
    func isOptionLetterBeforePortPair(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard position + 1 < live.count else { return false }
        let shape = draft.shape(at: live[position])
        return shape.key.count == 1 && shape.key.allSatisfy(\.isLetter) && shape.suffix.isEmpty
            && SpokenAddress.startsPortPair(at: position + 1, in: live, of: draft)
    }

    /// Collects the dashes chaining the name after a name cue and returns the position of its last word.
    func nameDashes(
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
    func longOption(at position: Int, in live: [Int], of draft: Draft) -> SpokenCommand? {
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
    func takesOption(at next: Int, in live: [Int], of draft: Draft) -> Bool {
        !isFunctionWordEvidence(draft.shape(at: live[next]).key)
    }

    /// Turns a long option marker said in a command into the option.
    func replaceLongFlag(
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
    func optionSegments(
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
    static let pathJoiners: Set<String> = ["slash", "dot", "underscore"]

    /// The most letters one spoken short-option cluster joins: `tar -xzvf` and a little more.
    static let clusterLimit = 6

    /// The most letters one option said as a single word may have at a shell prompt: `-configuration`.
    static let optionWordLimit = 16

    /// Whether every word before `position` names a program, at a shell prompt: only then is a hyphen between words not the name's own.
    func followsOnlyPrograms(before position: Int, in live: [Int], of draft: Draft) -> Bool {
        destination == .terminal && position > 0
            && live[..<position].allSatisfy { Self.commands[draft.shape(at: $0).key] != nil }
    }

    /// The signs a symbolic permission mode is said with, and what each writes.
    static let modeSigns: [String: String] = ["plus": "+", "minus": "-"]

    /// The letters that name whose permissions a mode changes, and those that name the permissions.
    static let modeWho = "ugoa"
    static let modePermissions = "rwxXst"

    /// Writes a symbolic mode said after chmod as one word: "u plus x" is `u+x` and "plus rwx" is `+rwx`; returns the position to go on from.
    func replaceSymbolicMode(at position: Int, in live: inout [Int], of draft: inout Draft) -> Int? {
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
    func replaceShortFlag(at position: Int, in live: inout [Int], of draft: inout Draft) -> Bool {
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
    func followsSubcommand(before position: Int, in live: [Int], of draft: Draft) -> Bool {
        position > 1 && namesCommand(at: position - 2, in: live, of: draft)
            && !isFunctionWordEvidence(draft.shape(at: live[position - 1]).key)
    }

    /// The letters spelled after an option marker, each one spoken alone or after "capital", and how many words said them.
    func letterCluster(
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
    static func opensDottedNumber(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard position < live.count else { return false }
        let first = draft.shape(at: live[position])
        if first.core.first?.isNumber == true, first.core.contains(".") { return true }
        guard NumberWords.isNumber(first.key), first.suffix.isEmpty, position + 1 < live.count
        else { return false }
        return draft.shape(at: live[position + 1]).key == "point"
    }

    /// A spoken or written whole number after an option marker, `head -20`, and how many words said it.
    func numericOption(after position: Int, in live: [Int], of draft: Draft) -> (String, Int)? {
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

    static func isLatinLetters(_ word: String) -> Bool {
        word.unicodeScalars.allSatisfy { (65...90).contains($0.value) || (97...122).contains($0.value) }
    }
}
