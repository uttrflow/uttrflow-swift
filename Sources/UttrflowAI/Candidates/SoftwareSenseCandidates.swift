import UttrflowCore
import UttrflowDictionary

/// Everyday words with a software sense that sound like the word heard: "queue" for "cue". `DoubtfulWords` asks it only of a dictation about software. See Docs/cleanup.md.
struct SoftwareSenseCandidates: CandidateSource {
    /// The fewest different software words a dictation outside code holds, beside the word in question, before it is about software; one alone is common in everyday speech ("a table for two").
    static let fewestSoftwareWords = 2
    /// The fewest for a person who usually dictates into software tools; still one, because somebody who writes code also books a table for brunch.
    static let fewestSoftwareWordsWhenUsual = 1

    /// Whether this person usually dictates into software tools, read only when the answer changes what is offered.
    let usuallySoftware: @Sendable () async -> Bool

    init(usuallySoftware: @escaping @Sendable () async -> Bool = { false }) {
        self.usuallySoftware = usuallySoftware
    }

    func candidates(for word: Draft.Word, in situation: Situation) async -> [Reading] {
        Self.senses(soundingLike: word.text).map { Reading($0) }
    }

    /// The software senses a heard word could be, a plural "s" kept; none for a function word, a listed software word or a form of one, or an "-ing" form, whose place in a sentence no listed word takes.
    static func senses(soundingLike heard: String) -> [String] {
        let key = WordShape(heard).key
        guard key.count > 1, !key.hasSuffix("ing"), !FunctionWords.holds(key), !isSoftwareWord(key)
        else { return [] }
        return SoftwareSenses.offered.compactMap { sense in
            if PhonemeLexicon.shared.soundsConfusable(key, sense) { return sense }
            guard let split = WordForms.nameEnding(of: key), split.ending == "s",
                PhonemeLexicon.shared.soundsConfusable(split.name, sense)
            else { return nil }
            return sense + "s"
        }
    }

    /// The positions of the said words that a software sense sounds like, asking for less evidence of a person who usually dictates into software tools.
    func sensed(in said: [String], for situation: Situation) async -> Set<Int> {
        let sure = Self.sensed(in: said, for: situation)
        let likely = Self.sensed(in: said, for: situation, needing: Self.fewestSoftwareWordsWhenUsual)
        guard likely != sure else { return sure }
        return await usuallySoftware() ? likely : sure
    }

    /// The positions of the said words that a software sense sounds like, each in a dictation with at least `fewest` other software words; empty anywhere else.
    static func sensed(
        in said: [String], for situation: Situation, needing fewest: Int = fewestSoftwareWords
    ) -> Set<Int> {
        let marks = said.map(softwareWord(in:))
        let inCode = [.codeEditor, .terminal].contains(situation.destination)
        return Set(
            said.indices.filter { index in
                guard !senses(soundingLike: said[index]).isEmpty else { return false }
                let others = Set(marks.indices.filter { $0 != index }.compactMap { marks[$0] })
                return inCode
                    || others.count >= fewest && !others.isSubset(of: SoftwareSenses.everyday)
            })
    }

    /// Whether the word is a listed software word or a form of one.
    private static func isSoftwareWord(_ key: String) -> Bool { listed[key] != nil }

    /// The software word this one is a form of, or the shipped term it is; nil for any other word.
    private static func softwareWord(in heard: String) -> String? {
        let key = WordShape(heard).key
        return listed[key] ?? (terms.contains(key) ? key : nil)
    }

    /// Every listed software word under itself and each form speech gives it: "queues" and "queued" are "queue".
    private static let listed: [String: String] = {
        var found = Dictionary(uniqueKeysWithValues: SoftwareSenses.words.map { ($0, $0) })
        for word in SoftwareSenses.words.sorted() {
            for form in WordForms.inflections(of: word) where found[form] == nil { found[form] = word }
        }
        return found
    }()

    /// The shipped tools, languages, commands and concepts whose written form is no ordinary word, lower-cased; an acronym is as common in office speech.
    private static let terms = Set(
        TechnicalLexicon.terms
            .filter { [.tool, .language, .command, .concept].contains($0.category) }
            .map { $0.id.lowercased() }
            .filter { !GeneralVocabulary.isOrdinary($0) })
}
