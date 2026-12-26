import NaturalLanguage

/// Whether the words on both sides of a place are clauses of their own, read from the words alone. See `Docs/cleanup.md`.
package enum ClauseEvidence {
    /// The fewest words that can be read as opening a sentence of their own.
    package static let shortestOpening = 3

    /// "the shop is open | the cups are clean": the words before are a whole clause that takes no other, and the words after open a new one.
    package static func sentenceEnds(after previous: [String], before following: [String]) -> Bool {
        let before = previous.map(WordShape.init)
        let after = following.map(WordShape.init)
        guard opensSentence(after), isWholeClause(before) else { return false }
        return !SentenceBoundaryEvidence.sentenceRunsOn(
            previous.joined(separator: " "), into: following.joined(separator: " "))
    }

    /// "we cleaned the hall | the chairs go back on monday": a verb before the place and a new subject or an order after it, which is enough in speech the recogniser left unmarked.
    package static func thoughtEnds(after previous: [String], before following: [String]) -> Bool {
        let before = previous.map(WordShape.init)
        guard opensThought(following.map(WordShape.init)),
            holdsVerb(before[...], LexicalClass.tags(ofWords: before.map(\.core))[...])
        else { return false }
        return !SentenceBoundaryEvidence.sentenceRunsOn(
            previous.joined(separator: " "), into: following.joined(separator: " "))
    }

    /// Whether the words open on a subject with a verb after it, on "there is", or on an order with its object: "close the door", but not "look better".
    private static func opensThought(_ words: [WordShape]) -> Bool {
        guard words.count >= shortestOpening else { return false }
        let tags = LexicalClass.tags(ofWords: words.map(\.core))
        let opening = words[0].key
        if opening == "please" { return tags[1] == .verb }
        if opening == "there" { return FunctionWords.beForms.contains(words[1].key) }
        if tags[0] == .verb, !FunctionWords.beForms.contains(opening), !modals.contains(opening) {
            return FunctionWords.determiners.contains(words[1].key)
                || FunctionWords.possessives.contains(words[1].key)
                || ClauseWords.words(in: .quantifier).contains(words[1].key)
        }
        // "the shop sells bread | that is baked here": "that" carries on far more often than it opens.
        return opening != "that" && opensOnSubject(opening) && holdsVerb(words.dropFirst(), tags.dropFirst())
    }

    private static func holdsVerb(_ words: ArraySlice<WordShape>, _ tags: ArraySlice<NLTag?>) -> Bool {
        zip(words, tags).contains { isVerb($0, $1) }
    }

    /// Whether the word can begin a subject: "we", "the", "our", "every".
    private static func opensOnSubject(_ key: String) -> Bool {
        FunctionWords.subjectPronouns.contains(key) || ClauseWords.words(in: .subject).contains(key)
            || FunctionWords.determiners.contains(key) || FunctionWords.possessives.contains(key)
            || ClauseWords.words(in: .quantifier).contains(key)
    }

    /// Whether the words are a subject, its verb straight after it, and no second subject with a verb.
    static func isOneClause(_ words: [WordShape]) -> Bool {
        guard words.count > 1 else { return false }
        let tags = LexicalClass.tags(ofWords: words.map(\.core))
        guard let subject = subjectEnd(words, tags) else { return false }
        let verb = skippingAdverbs(from: subject, in: tags)
        return verb < words.count && isVerb(words[verb], tags[verb])
            && SentenceBoundaryEvidence.subjectVerbPairs(Array(tags.dropFirst(verb + 1))) == 0
    }

    /// A subject with its verb straight after it, and no word that would make the next clause part of this one.
    private static func isWholeClause(_ words: [WordShape]) -> Bool {
        let tags = LexicalClass.tags(ofWords: words.map(\.core))
        guard words.count > 2, !words.contains(where: { joining.contains($0.key) }),
            let subject = subjectEnd(words, tags)
        else { return false }
        let verb = skippingAdverbs(from: subject, in: tags)
        guard verb < words.count, isVerb(words[verb], tags[verb]) else { return false }
        guard !leadsOn(words, tags, afterPronoun: subject == 1) else { return false }
        let cores = words.map(\.core)
        return !words.indices.contains { index in
            guard tags[index] == .verb || tags[index] == .adjective else { return false }
            return ClauseWords.words(in: .clauseTaker).contains(
                LexicalClass.lemma(ofWordAt: index, in: cores) ?? words[index].key)
        }
    }

    /// Whether the last word is one a clause often follows: "we found", "they were surprised", "he acts like", "i have a feeling", "the day".
    private static func leadsOn(_ words: [WordShape], _ tags: [NLTag?], afterPronoun: Bool) -> Bool {
        guard let last = words.last, let tag = tags[words.count - 1] else { return true }
        if leadingOn.contains(tag) || ClauseWords.words(in: .clauseHead).contains(last.key) { return true }
        if afterPronoun, tag == .verb || tag == .adjective { return true }
        return ClauseWords.words(in: .timeNoun).contains(last.key) && words[words.count - 2].key == "the"
    }

    /// Words that begin a sentence and cannot be a relative clause: "the shop is open", but not "the team wrote" after "the report".
    private static func opensSentence(_ words: [WordShape]) -> Bool {
        let tags = LexicalClass.tags(ofWords: words.map(\.core))
        guard words.count >= shortestOpening, let last = words.last,
            !FunctionWords.seamPrepositions.contains(last.key)
        else {
            return false
        }
        if words[0].key == "please" { return tags[1] == .verb }
        if QuestionShape.verbsBeforeSubject.contains(words[0].key) || words[0].key == "do" {
            return FunctionWords.subjectPronouns.contains(words[1].key)
        }
        guard let subject = subjectEnd(words, tags) else { return false }
        return hasOwnObject(words, tags, from: skippingAdverbs(from: subject, in: tags))
    }

    /// Whether the verb at `start` is followed by its own object or complement, which a relative clause leaves out.
    private static func hasOwnObject(_ words: [WordShape], _ tags: [NLTag?], from start: Int) -> Bool {
        guard start < words.count else { return false }
        var verb = start
        if modals.contains(words[verb].key) {
            verb = skippingAdverbs(from: verb + 1, in: tags)
        }
        guard verb < words.count, isVerb(words[verb], tags[verb]) else { return false }
        // "needs to send him an invoice", "carry out the plan": the last verb of the run holds the object.
        while verb + 2 < words.count, words[verb + 1].key == "to", tags[verb + 2] == .verb { verb += 2 }
        var object = skippingAdverbs(from: verb + 1, in: tags)
        if object < words.count, tags[object] == .particle { object += 1 }
        guard object < words.count else { return false }
        let lemma = LexicalClass.lemma(ofWordAt: verb, in: words.map(\.core)) ?? words[verb].key
        if ClauseWords.words(in: .linkingVerb).contains(lemma)
            || FunctionWords.beForms.contains(words[verb].key),
            tags[object] == .adjective
        {
            return true
        }
        if FunctionWords.objectOnlyPronouns.contains(words[object].key) { object += 1 }
        // "the team wrote this week" names a time and still leaves its object out, so only these open one.
        return object < words.count - 1
            && (articles.contains(words[object].key) || FunctionWords.possessives.contains(words[object].key))
    }

    /// Where the subject the words open on ends, or nil where they open on none: past "we", past "the lamp on the desk".
    private static func subjectEnd(_ words: [WordShape], _ tags: [NLTag?]) -> Int? {
        let opening = words[0].key
        if FunctionWords.subjectPronouns.contains(opening)
            || ClauseWords.words(in: .subject).contains(opening)
        {
            return 1
        }
        guard
            FunctionWords.determiners.contains(opening) || FunctionWords.possessives.contains(opening)
                || ClauseWords.words(in: .quantifier).contains(opening)
        else { return nil }
        var end = 1
        while end < words.count {
            let ledByPreposition = tags[end - 1] == .preposition
            guard let tag = tags[end],
                nominal.contains(tag) || tag == .preposition && !ledByPreposition
                    || ledByPreposition && tag == .determiner
            else { break }
            end += 1
        }
        return tags[end - 1] == .noun ? end : nil
    }

    private static func skippingAdverbs(from start: Int, in tags: [NLTag?]) -> Int {
        tags.indices.first { $0 >= start && tags[$0] != .adverb } ?? tags.count
    }

    private static func isVerb(_ word: WordShape, _ tag: NLTag?) -> Bool {
        tag == .verb || FunctionWords.beForms.contains(word.key) || modals.contains(word.key)
    }

    private static let nominal: Set<NLTag> = [.noun, .adjective, .number, .personalName, .placeName]
    private static let leadingOn: Set<NLTag> = [.preposition, .conjunction, .determiner, .particle]
    private static let articles: Set<String> = ["a", "an", "the"]
    private static let modals = FunctionWords.modals.union(["may"])
    /// Words that tie a clause to the next one: "when it builds | the app starts".
    private static let joining = FunctionWords.subordinators.union(QuestionShape.questionWords)
        .union(ClauseWords.words(in: .joining))
}
