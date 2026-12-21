// What tells a spoken mark name from the same word used as a word.
import NaturalLanguage
import UttrflowCore

extension SpokenPunctuationPass {
    /// The marks said by name, filed under the word each name opens on and kept in file order, so a longer name is still tried first.
    static let marksByOpening = Dictionary(
        grouping: SpokenCommands.marks.filter { !$0.words.isEmpty }, by: { $0.words[0] })

    /// How many words name a mark already written on the word before, as a model writes ", comma,"; nil when none does.
    func echoedName(at position: Int, in live: [Int], of draft: Draft) -> Int? {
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
    func isEvidenced(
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

    /// Names that stand between two phrases, where the noun "comma" or "colon" would instead be the object or modifier of the word before.
    static let seamNames: Set<[String]> = [["comma"], ["colon"]]

    /// Word classes after which the noun reading takes the name as an object or modifier: "has colon trouble", "from colon cancer", "and colon cancer".
    static let nounTakers: Set<NLTag> = [.verb, .preposition, .adjective, .determiner, .conjunction]

    /// Whether a spoken comma or colon follows a word that closes a phrase, so it is not the object or modifier of that word and does not join the word after it into a compound.
    func closesAPhrase(_ words: [String], at position: Int, in live: [Int], of draft: Draft) -> Bool {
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

    func isFunctionWordEvidence(_ word: String) -> Bool {
        FunctionWords.holds(word) || Self.isRomanisedHindiEvidence(word)
    }

    /// Whether a romanised Hindi word can follow an explicitly spoken mark: a conjunction, postposition or pronoun in `hindi-words.json`, in any listed spelling.
    static func isRomanisedHindiEvidence(_ word: String) -> Bool {
        guard let key = HindiWords.spellingKey(of: word) else { return false }
        return !HindiWords.classes(of: key).isDisjoint(with: [.conjunction, .postposition, .pronoun])
    }

    /// The word indices of ordinary names said more than once in one sentence, which is a list rather than a noun.
    func repeatedNames(in live: [Int], of draft: Draft) -> Set<Int> {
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
    func isVerb(_ words: [String], at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard words == ["dash"] || words == ["hyphen"], position + 1 < live.count else { return false }
        return Self.particles.contains(draft.shape(at: live[position + 1]).key)
    }

    /// A full stop is used where the text closes or commas or pauses bracket its name; a hyphen or dash is used only where it does not.
    func isPlaced(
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
    func isCommaBracketed(
        before next: Int, spanning length: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        guard next < live.count, next > length else { return false }
        return draft.shape(at: live[next - length - 1]).suffix.hasSuffix(",")
            && draft.shape(at: live[next - 1]).suffix.hasSuffix(",")
    }

    /// A speaker sets a dictated full stop apart with a sentence-length silence on each side of its name.
    func isPauseBracketed(
        before next: Int, spanning length: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        guard next < live.count, next > length,
            let before = draft.pause(before: live[next - length]), let after = draft.pause(before: live[next])
        else { return false }
        return before >= sentencePause && after >= sentencePause
    }

    /// Whether the recogniser stopped after the name and began the next sentence with a capital, which says the name closed its sentence.
    func isStoppedBeforeCapital(before next: Int, in live: [Int], of draft: Draft) -> Bool {
        guard next > 0, next < live.count, draft.shape(at: live[next - 1]).suffix == "." else { return false }
        return draft.words[live[next]].text.first(where: \.isLetter)?.isUppercase ?? false
    }

    /// Whether a determiner-led clause starts at `next`, so a full stop before it is a sentence boundary.
    func opensDeterminerClause(
        at next: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        guard next < live.count, next + 1 < live.count else { return false }
        let head = draft.shape(at: live[next]).key
        guard MentionGuard.determiners.contains(head) else { return false }
        return LexicalClass.tag(ofWordAt: next + 1, in: live.map { draft.shape(at: $0).key })
            .map { $0 == .noun || $0 == .verb } ?? false
    }

    /// Whether the text ends at `next`, or a layout word, a numbered list, a layout mark or a closing quote stands there.
    func closes(at next: Int, in live: [Int], of draft: Draft) -> Bool {
        next == live.count || draft.words[live[next]].isLayoutMark
            || SpokenCommands.closings.contains { draft.spells($0.words, at: next, in: live) }
            || SpokenCommands.layout.contains { draft.spells($0.words, at: next, in: live) }
            || LayoutWordsPass.opensList(at: next, in: live, of: draft)
    }
}
