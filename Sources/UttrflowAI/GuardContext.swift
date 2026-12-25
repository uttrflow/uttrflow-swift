import UttrflowCore
import UttrflowDictionary

// The guard's evidence that a word was misheard: the dictation itself says the sound-alike that belongs there.
extension MeaningPreservationGuard {
    /// The kept words the rewrite replaced one for one with a sound-alike the speaker said elsewhere, here or in the text said `before`. See Docs/cleanup.md.
    static func contextBacked(
        _ draft: Draft, aligned: RewriteAlignment, before: String = ""
    ) -> Set<Int> {
        guard !aligned.changes.isEmpty else { return [] }
        let settled = Set(draft.words.filter(\.settled).map { WordShape($0.text).key })
        var said: [String: Int] = [:]
        for token in grammarTokens(before) + aligned.kept { said[token.matching, default: 0] += 1 }
        // Two Hindi words a phoneme apart are two words ("thak", "theek"), which no list here can tell from a mishearing.
        let hindi = WordCorrectionEngine.speaksHindi(aligned.kept.map(\.matching))
        var backed: Set<Int> = []
        for change in aligned.changes where change.kept.count == change.rewritten.count {
            for (index, place) in zip(change.kept, change.rewritten) {
                let heard = aligned.kept[index]
                let meant = aligned.rewritten[place]
                // The topic is the word said at least as often, so one stray mention never overrules the usual word.
                guard heard.matching != meant.matching, !settled.contains(heard.matching),
                    said[meant.matching, default: 0] >= said[heard.matching, default: 0],
                    mayBeMisheard(heard), mayBeMisheard(meant),
                    GeneralVocabulary.soundAlikes(of: heard.matching).contains(meant.matching)
                        || !hindi && ReadingRestraint.isWorthOffering(meant.matching, for: heard.matching)
                else { continue }
                backed.insert(index)
            }
        }
        return backed
    }

    /// Whether context may decide this word at all: never a small word, a number, a negation or a name, whose sound-alike changes who, how many or whether.
    private static func mayBeMisheard(_ token: GrammarToken) -> Bool {
        let word = token.matching
        guard token.isPlain, !FunctionWords.holds(token.lookup), !isNegation(word),
            !word.contains(where: \.isNumber), numberWords[word] == nil, ordinalNumerals[word] == nil
        else { return false }
        guard token.text.first?.isUppercase == true else { return true }
        return token.startsSentence && !LexicalClass.isNameInDictionary(token.text)
    }
}
