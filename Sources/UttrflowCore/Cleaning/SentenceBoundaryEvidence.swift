import NaturalLanguage

/// The lexical-class and phrase evidence that decides whether a stop fell inside a sentence.
public enum SentenceBoundaryEvidence {
    /// Whether the words on both sides show that the sentence carried on; `leading` is the sentence's words before `text`, read to tell a noun "look" and a clause a loose phrase belongs to, and `stopWritten` says the recogniser or a model, not the rules closing a piece, ended `text` with a stop, which a subject before its verb ("My manager. Wants") keeps.
    public static func sentenceRunsOn(
        _ text: String, into next: String, after leading: String = "", stopWritten: Bool = false
    ) -> Bool {
        let previous = WordTokens.words(text, .display).map(WordShape.init)
        let following = WordTokens.words(next, .display).map(WordShape.init)
        guard !previous.isEmpty, let first = following.first else { return false }
        // "the" closing "usne paise diye the" is the Hindi word थे: it ends its clause, so nothing here reads it as an article.
        if let last = previous.last, HindiWords.readsAsHindi(last.core, inSentence: previous.map(\.core)) {
            return false
        }
        let sentence = WordTokens.words(leading, .display).map(WordShape.init) + previous
        if endsInNounLook(sentence.map(\.key)) { return false }
        // An earlier sentence may be the one the condition belongs to, so only a condition said alone runs on.
        if text.last == ".", lastSentence(of: previous).count == previous.count,
            opensDependentFragment(previous)
        {
            return true
        }
        if opensOnPostmodifier(following) || opensDependentFragment(following) || endsInOpenFragment(previous)
            || opensLoosePhrase(following, after: sentence) || awaitsNoun(sentence, following)
        {
            return true
        }
        if leadsIntoNext(previous, following) || opensWithAPhrase(previous, following)
            || completesFinalPhrase(previous, following) || completesSeamPreposition(previous, following)
            || (!stopWritten && splitsSubjectFromPredicate(previous, following))
            || (!stopWritten && continuesLoneSubject(previous, following))
            || awaitsComplement(previous, following) || awaitsClauseVerb(previous, following)
            || takesObject(previous, following)
            || continuesAcrossConjunction(previous, following, stopWritten: stopWritten)
        {
            return true
        }
        return first.key == "because" && following.count > 1
    }

    /// "checked the notes. And filed them", "on Monday. Or on Friday": words after a conjunction that open on an inflected verb share the subject before a written stop, and words with no verb are no sentence; a conjunction before its own subject and verb, or before a bare verb giving an order ("And ask them"), opens one. Where no stop was written, a conjunction carries the speaker's sentence on.
    private static func continuesAcrossConjunction(
        _ previous: [WordShape], _ following: [WordShape], stopWritten: Bool
    ) -> Bool {
        guard let first = following.first, following.count > 1 else { return false }
        let clauseEnd = following.firstIndex(where: \.endsSentence).map { $0 + 1 } ?? following.count
        let words = previous.map(\.core) + [first.key] + following.prefix(clauseEnd).dropFirst().map(\.core)
        let tags = LexicalClass.tags(ofWords: words).dropFirst(previous.count)
        guard tags.first == .conjunction || FunctionWords.isCoordinator(first.key) else { return false }
        guard stopWritten else { return true }
        let rest = tags.dropFirst()
        guard !rest.contains(.otherWord) else { return false }
        guard let verb = rest.firstIndex(where: { $0 != .adverb }), rest[verb] == .verb else {
            return !rest.contains(.verb)
        }
        return LexicalClass.lemma(ofWordAt: verb, in: words) != words[verb].lowercased()
    }

    /// "the shop he spoke of. Lunch is ready": whether a stop written after the clause's words ends it, its closing preposition's object standing before it, as a subject straight after a head noun or a question word shows.
    package static func endsOnStrandedPreposition(_ words: [String]) -> Bool {
        let clause = words.map(WordShape.init)
        guard clause.count > 3, let last = clause.last, FunctionWords.closesWhenStopped(last.core) else {
            return false
        }
        let tags = LexicalClass.tags(ofWords: clause.map(\.core))
        guard let closing = tags.last, closing == .preposition || closing == .particle else { return false }
        return (1..<(clause.count - 2)).contains { index in
            tags[index] == .pronoun && QuestionShape.subjects.contains(clause[index].key)
                && (tags[index - 1].map(gapHeadClasses.contains) == true
                    || FunctionWords.objectGapHeads.contains(clause[index - 1].key))
        }
    }

    /// "without any. changes", "walked through. the old town": the last word's class, read with the next words, leads on into them.
    private static func leadsIntoNext(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard let last = previous.last, let first = following.first else { return false }
        if MarkLegality.verdict(.stop, after: last.core) == .illegal { return true }
        let clauseEnd = following.firstIndex(where: \.endsSentence).map { $0 + 1 } ?? following.count
        let fragment = following.prefix(clauseEnd)
        let tags = LexicalClass.tags(
            ofWords: previous.map(\.core) + [first.key] + fragment.dropFirst().map(\.core))
        let lastIndex = previous.count - 1
        let next = tags[previous.count]
        switch tags[lastIndex] {
        case .conjunction:
            return true
        case .determiner:
            let modifiers: Set<NLTag> = [.adjective, .number, .otherWord]
            let head = tags.dropFirst(previous.count).first { $0.map(modifiers.contains) != true }
            return FunctionWords.leadsOn(last.core) || head == .noun
                || (lastIndex > 0 && tags[lastIndex - 1] == .preposition)
        case .particle:
            return next == .verb
        case .preposition:
            let opensNounPhrase: Set<NLTag> = [.determiner, .noun, .pronoun, .number, .adjective]
            guard let next, opensNounPhrase.contains(next) else { return false }
            return !tags.dropFirst(previous.count).contains(.verb)
        default:
            return false
        }
    }

    /// "failed. on the release branch" runs on; "taken. in the morning we moved it" is a fronted phrase opening a clause.
    private static func opensWithAPhrase(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard following.count > 1,
            determiners.contains(following[1].key) || following[1].core.first?.isUppercase == true
        else { return false }
        // "by the time we arrived it had left": a second subject with its verb is a sentence the phrase only opens.
        if neverFronted.contains(following[0].key) { return !holdsTwoClauses(following) }
        return seamPrepositions.contains(following[0].key) && isVerbless(following, after: previous)
    }

    /// "at noon. if the hall is booked.": a subordinate clause up to the next stop with no main clause of its own.
    public static func opensDependentFragment(_ next: String) -> Bool {
        opensDependentFragment(WordTokens.words(next, .display).map(WordShape.init))
    }

    private static func opensDependentFragment(_ following: [WordShape]) -> Bool {
        guard following.count > 1, subordinators.contains(following[0].key) else { return false }
        let clauseEnd = following.firstIndex(where: \.endsSentence).map { $0 + 1 } ?? following.count
        let fragment = following.prefix(clauseEnd)
        if fragment.count > longestFragmentWords { return false }
        if fragment.last?.suffix.contains("?") == true { return false }
        if fragment.dropLast().contains(where: \.endsClause) { return false }
        if endsOnImperative(Array(fragment)) { return false }
        return subjectVerbPairs(LexicalClass.tags(ofWords: fragment.dropFirst().map(\.core))) < 2
    }

    /// "at noon. if the hall is booked | then call": the words after the last stop open a subordinate clause the cut leaves without its main clause, so the sentence runs on and the stop before the clause is judged on the whole clause.
    private static func endsInOpenFragment(_ previous: [WordShape]) -> Bool {
        guard let last = previous.last, !last.endsSentence,
            let stop = previous.lastIndex(where: \.endsSentence)
        else { return false }
        return opensDependentFragment(Array(previous[(stop + 1)...]))
    }

    /// "if nobody answers leave it with the shop": a clause with its own verb, then a bare verb taking an object, is a whole sentence.
    private static func endsOnImperative(_ fragment: [WordShape]) -> Bool {
        guard fragment.count > 3 else { return false }
        let headTags = LexicalClass.tags(ofWords: fragment.dropLast().map(\.core))
        for split in 2..<(fragment.count - 1) {
            let head = fragment[1..<split]
            let tail = fragment[split...].map(\.core)
            guard let last = head.last, !bareVerbLeaders.contains(last.key),
                imperativeObjects.contains(fragment[split + 1].key)
                    || imperativeParticles.contains(fragment[split + 1].key)
                    || fragment[split + 1].key == "to"
                    || FunctionWords.determiners.contains(fragment[split + 1].key)
            else { continue }
            let headHasVerb =
                headTags[1..<split].contains(.verb)
                || (head.count > 1 && clauseSubjects.contains(head[head.startIndex].key))
            guard headHasVerb, headTags[split - 1] != .pronoun,
                LexicalClass.tags(ofWords: tail).first == .verb,
                LexicalClass.lemma(ofWordAt: 0, in: tail) == fragment[split].key
            else { continue }
            return true
        }
        return false
    }

    /// Whether the words up to the next stop hold two subjects with their verbs.
    private static func holdsTwoClauses(_ following: [WordShape]) -> Bool {
        let clauseEnd = following.firstIndex(where: \.endsSentence).map { $0 + 1 } ?? following.count
        return subjectVerbPairs(LexicalClass.tags(ofWords: following.prefix(clauseEnd).map(\.core))) > 1
    }

    /// How many subject-then-verb runs the tags hold: one for a lone subordinate clause, two once a main clause follows.
    static func subjectVerbPairs(_ tags: [NLTag?]) -> Int {
        var pairs = 0
        var sawSubject = false
        for tag in tags {
            if tag == .pronoun || tag == .noun || tag == .personalName {
                sawSubject = true
            } else if tag == .verb, sawSubject {
                pairs += 1
                sawSubject = false
            }
        }
        return pairs
    }

    /// "a new line. of shoes": "of" attaches a phrase to the noun before it and opens no sentence, bar the idiom "of course".
    private static func opensOnPostmodifier(_ following: [WordShape]) -> Bool {
        guard following.count > 1, following[0].key == "of" else { return false }
        return following[1].key != "course"
    }

    /// "the bell rings. for the last lap", "we meet. on friday unless it snows": a phrase with no clause of its own, after words that have one.
    private static func opensLoosePhrase(_ following: [WordShape], after previous: [WordShape]) -> Bool {
        let clauseEnd = following.firstIndex(where: \.endsSentence).map { $0 + 1 } ?? following.count
        let fragment = Array(following.prefix(clauseEnd))
        guard fragment.count > 2, loosePhraseOpeners.contains(fragment[0].key),
            fragment.last?.suffix.contains("?") != true, !fragment.dropLast().contains(where: \.endsClause)
        else { return false }
        let head = lastSentence(of: previous)
        let tags = LexicalClass.tags(ofWords: (head + fragment).map(\.core))
        guard tags.prefix(head.count).contains(.verb) else { return false }
        // "lock the shed. before the storm comes": the opener's own clause and no other; "before the storm we" opens a new one.
        if ClauseEvidence.isOneClause(Array(fragment.dropFirst())) { return true }
        let condition = fragment.firstIndex { subordinators.contains($0.key) } ?? fragment.count
        return !tags.dropFirst(head.count).prefix(condition).contains(.verb)
            && (condition == fragment.count || opensDependentFragment(Array(fragment[condition...])))
    }

    /// "it has an open. window": "a" or "an" with only its adjective leaves the noun to the next words.
    private static func awaitsNoun(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard let article = previous.dropLast().last?.key, article == "a" || article == "an" else {
            return false
        }
        let tags = LexicalClass.tags(ofWords: (previous + following).map(\.core))
        return tags[previous.count - 1] == .adjective && tags[previous.count] == .noun
    }

    /// Whether the words up to the next stop hold no verb, read in context with the words before them.
    private static func isVerbless(_ following: [WordShape], after previous: [WordShape]) -> Bool {
        let clauseEnd = following.firstIndex(where: \.endsSentence).map { $0 + 1 } ?? following.count
        let tags = LexicalClass.tags(ofWords: (previous + following.prefix(clauseEnd)).map(\.core))
            .dropFirst(previous.count)
        return !tags.contains(.verb)
    }

    /// "on. A4 paper", "see you in. Boston": a verbless fragment is the object of a preposition not closing a phrasal verb. See `Docs/cleanup.md`.
    private static func completesSeamPreposition(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard let last = previous.last, seamPrepositions.contains(last.key), following.count > 1 else {
            return false
        }
        let clauseEnd = following.firstIndex(where: \.endsSentence).map { $0 + 1 } ?? following.count
        let fragment = following.prefix(clauseEnd)
        let allTags = LexicalClass.tags(ofWords: (previous + fragment).map(\.core))
        let words = (previous + fragment).map(\.core)
        let opensOnName = LexicalClass.isNamed(
            fragment[fragment.startIndex].core, in: words.joined(separator: " "))
        if previous.count > 1, allTags[previous.count - 2] == .pronoun, !opensOnName { return false }
        let tags = allTags.dropFirst(previous.count)
        guard !tags.contains(.verb), !tags.contains(.otherWord), let opening = tags.first else {
            return false
        }
        if fragment[fragment.startIndex].core.contains(where: \.isNumber) { return true }
        return opening != .pronoun && opening != .interjection
    }

    /// "my pin. is 2244": a verbless subject before the seam and a verb opening the words after it are one clause.
    private static func splitsSubjectFromPredicate(
        _ previous: [WordShape], _ following: [WordShape]
    ) -> Bool {
        let head = lastSentence(of: previous)
        guard head.count > 1 else { return false }
        let tags = LexicalClass.tags(ofWords: (head + following).map(\.core))
        guard tags.count > head.count, tags[head.count] == .verb,
            tags[0] != .preposition, tags[head.count - 1] == .noun
        else { return false }
        return !tags.prefix(head.count).contains(.verb)
    }

    /// "she. booked the room", "please. fix it", "he keeps. writing it": a lone subject pronoun or "please" is no sentence, so a verb after it, or an "-ing" verb after the pronoun's own verb, carries it on.
    private static func continuesLoneSubject(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        let head = Array(lastSentence(of: previous))
        guard let opener = head.first, let first = following.first, head.count <= 2,
            QuestionShape.newSubjects.contains(opener.key) || (opener.key == "please" && head.count == 1)
        else { return false }
        let clauseEnd = following.firstIndex(where: \.endsSentence).map { $0 + 1 } ?? following.count
        // Words that ask a question open a sentence of their own: "yes, please. do you have it".
        guard !QuestionShape.asks(Array(following.prefix(clauseEnd))) else { return false }
        let words = (head + following.prefix(2)).map(\.core)
        let tags = LexicalClass.tags(ofWords: words)
        guard tags[head.count] == .verb else { return false }
        guard head.count == 2 else { return true }
        // A participle, not a base form that ends in "ing" like "bring" or a word with no dictionary form, completes the pronoun's verb.
        guard tags[1] == .verb, first.key.hasSuffix("ing"),
            let lemma = LexicalClass.lemma(ofWordAt: head.count, in: words)
        else { return false }
        return lemma.lowercased() != first.key
    }

    /// The words after the last stop in `previous`, its final word's own stop aside.
    private static func lastSentence(of previous: [WordShape]) -> ArraySlice<WordShape> {
        previous[(previous.dropLast().lastIndex(where: \.endsSentence).map { $0 + 1 } ?? 0)...]
    }

    /// "my pin is. 2244": a form of "be" straight after its noun subject leaves its complement to the next words.
    private static func awaitsComplement(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard previous.count > 1, !following.isEmpty else { return false }
        let words = (previous + following).map(\.core)
        guard LexicalClass.lemma(ofWordAt: previous.count - 1, in: words) == "be" else { return false }
        let tags = LexicalClass.tags(ofWords: words)
        return tags[previous.count - 2] == .noun
    }

    /// "call me when you. get there": a subordinate clause with a subject and no verb yet leaves its verb to the next words.
    private static func awaitsClauseVerb(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard let first = following.first else { return false }
        let head = Array(lastSentence(of: previous))
        guard let opener = head.lastIndex(where: { subordinators.contains($0.key) }),
            (1...3).contains(head.count - opener - 1)
        else { return false }
        let tags = LexicalClass.tags(ofWords: (head + [first]).map(\.core))
        let subject = tags[(opener + 1)..<head.count]
        return tags[head.count] == .verb && !subject.contains(.verb)
    }

    /// "i can. finish it today": a modal straight after its pronoun subject leaves its verb to the next words.
    public static func modalAwaitsVerb(_ text: String, into next: String) -> Bool {
        awaitsVerb(
            WordTokens.words(text, .display).map(WordShape.init),
            WordTokens.words(next, .display).map(WordShape.init))
    }

    private static func awaitsVerb(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard previous.count > 1, let last = previous.last, modals.contains(last.key), !following.isEmpty
        else {
            return false
        }
        let tags = LexicalClass.tags(ofWords: (previous.map(\.core) + following.prefix(2).map(\.key)))
        return tags[previous.count] == .verb
            && (tags[previous.count - 2] == .pronoun
                || QuestionShape.subjects.contains(previous[previous.count - 2].key))
    }

    /// "went to the, store": a comma after a word that cannot end a phrase splits it, and the model places the comma it owns.
    public static func commaSplitsClosedPhrase(_ word: String, into next: String) -> Bool {
        let shape = WordShape(word)
        guard shape.suffix == ",", shape.prefix.isEmpty else { return false }
        // A capital A is a label, so the comma after it belongs to the list.
        guard !shape.isLetterA else { return false }
        let key = shape.key
        let upcoming = WordTokens.words(next, .display).prefix(1).map { $0.lowercased() }
        if let word = upcoming.first, QuestionShape.subjects.contains(word) { return false }
        if determiners.contains(key) || key == "of" || key == "and" { return true }
        guard commaPrepositions.contains(key) else { return false }
        let tags = LexicalClass.tags(ofWords: [shape.core] + WordTokens.words(next, .display).prefix(1))
        guard tags.count > 1, let opening = tags[1] else { return false }
        return [.determiner, .noun, .adjective, .number].contains(opening)
    }

    /// "please review. the notes for the release": a verbless phrase opening on a determiner is the object of the verb before the seam.
    private static func takesObject(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard following.count > 1, determiners.contains(following[0].key) else { return false }
        let tags = LexicalClass.tags(ofWords: (previous + following).map(\.core))
        return tags[previous.count - 1] == .verb && isVerbless(following, after: previous)
    }

    private static func completesFinalPhrase(_ previous: [WordShape], _ following: [WordShape]) -> Bool {
        guard let first = following.first else { return false }
        let previousKeys = previous.map(\.key)
        let completesReportedVerb =
            seamObjectEndings.contains { previousKeys.suffix($0.count).elementsEqual($0) }
            && !endsInNounLook(previousKeys)
        let startsObject =
            determiners.contains(first.key)
            || (following.count > 1 && first.core.first?.isUppercase == true)
        return completesReportedVerb && (startsObject || following.count > 1)
    }

    /// "take a look", "have a quick look": a determiner in the two words before "look" makes it a noun that closes the sentence.
    private static func endsInNounLook(_ keys: [String]) -> Bool {
        keys.last == "look" && keys.dropLast().suffix(2).contains { determiners.contains($0) }
    }

    private static let determiners = FunctionWords.boundaryDeterminers
    /// Words the tagger reads as a preposition, subordinator or adverb either way, which cannot close a sentence as a particle can ("move on", "let it through").
    private static let neverFronted = FunctionWords.neverFronted
    private static let clauseSubjects = QuestionShape.subjects.union(["nobody", "nothing"])
    private static let imperativeObjects = FunctionWords.imperativeObjects
    private static let imperativeParticles: Set<String> = ["back", "out", "off"]
    /// Words a bare verb follows inside one clause: "if you can leave it", "if you want to leave it".
    private static let bareVerbLeaders = QuestionShape.verbsBeforeSubject.union(FunctionWords.bareVerbLeaders)
    private static let modals = FunctionWords.modals
    /// Prepositions that take an object after a comma; "on", "in" and "up" close a phrasal verb ("hold on, wait").
    private static let commaPrepositions = FunctionWords.commaPrepositions
    private static let seamPrepositions = FunctionWords.seamPrepositions
    private static let seamObjectEndings: [[String]] = [
        ["could", "finish"], ["pick", "up"], ["look"], ["covers"],
    ]
    private static let subordinators = FunctionWords.subordinators
    private static let loosePhraseOpeners = FunctionWords.loosePhraseOpeners
    /// The most words a lone subordinate fragment holds, its opener included; a longer clause has a main clause the tags missed.
    private static let longestFragmentWords = 9
    /// The classes of a head a relative clause's object gap refers back to: "the town we moved from".
    private static let gapHeadClasses: Set<NLTag> = [.noun, .number]
}
