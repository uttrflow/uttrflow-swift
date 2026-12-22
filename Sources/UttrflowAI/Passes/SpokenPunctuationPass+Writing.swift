// Pairing a mark with its partner and writing it onto the words.
import NaturalLanguage
import UttrflowCore

extension SpokenPunctuationPass {
    /// A spoken bracket, or a partnered name, is a mark only as half of a pair around words: an opening needs its closing later in the sentence, a bracket closing needs its opening.
    func isPaired(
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
    static func firstIndex<C: RandomAccessCollection>(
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
    func closingIndex(in live: [Int], of draft: Draft) -> ClosingIndex {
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
    func track(_ mark: String, in open: inout [Character]) {
        guard SpokenCommands.isBracket(mark), let bracket = mark.first else { return }
        if WordShape.bracketOpeners[bracket] != nil { open.removeLast() } else { open.append(bracket) }
    }

    func mark(_ value: String, literalHyphens: Bool) -> String {
        literalHyphens && value == "\u{2014}" ? "-" : value
    }

    /// The word with the spoken mark on its end; a question mark and an exclamation mark, in either order, make a pair.
    static func marked(_ text: String, with mark: String) -> String {
        // The character before the last one keeps an existing "?!" or "!?" from taking a third mark.
        guard mark == "?" || mark == "!", let last = text.last, "?!".contains(last), String(last) != mark,
            !"?!".contains(text.dropLast().last ?? " ")
        else { return WordShape.marked(text, with: mark) }
        return text + mark
    }

    /// Whether an opening quote's name follows its subject, "I quote" or "to quote", so the word is the verb and stays.
    static func quotesAsVerb(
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
    func attach(
        _ mark: String, kind: SpokenMarkKind, at position: Int, spanning length: Int,
        in live: inout [Int], of draft: inout Draft, keepingName: Bool = false
    ) -> Bool {
        let after = position + length
        // An opening or leading mark needs the word it goes on after it, a standalone one a word on each side, every other the one before.
        let needsBefore = !kind.attachesAfter
        let needsAfter = kind.attachesAfter || kind == .standalone
        guard !needsBefore || position > 0, !needsAfter || after < live.count else { return false }
        let fuses =
            kind == .joining && mark.count == 1 && mark.first.map { !MarkSpacing.spacesJoin($0) } == true
        // A stop's name ending the text is not the next word: this name is read and dropped, and the stop written.
        if fuses, Self.namesFinalStop(at: after, in: live, of: draft) {
            // A name carrying a mark already written stays, since dropping it would drop that mark too.
            guard live[position..<after].allSatisfy({ draft.shape(at: $0).prefix.isEmpty }) else {
                return false
            }
            for index in live[position..<after] { draft.remove(at: index, by: Self.id) }
            live.removeSubrange(position..<after)
            return true
        }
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
        } else if fuses {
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
