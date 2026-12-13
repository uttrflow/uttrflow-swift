// How a single word or the text's tail reads, for deciding whether a spoken name is a mark.
import NaturalLanguage
import UttrflowCore

extension SpokenPunctuationPass {
    /// Whether the rest of the text is a full stop's name.
    static func namesFinalStop(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        SpokenCommands.marks.contains {
            $0.text == "." && position + $0.words.count == live.count
                && draft.spells($0.words, at: position, in: live)
        }
    }

    /// Whether a word is a noun after both "the" and "a", which a word read alone as an adjective or a verb can still be: "the subject", "a subject".
    static func isNoun(_ word: String) -> Bool {
        ["the", "a"].allSatisfy { LexicalClass.tag(ofWordAt: 1, in: [$0, word]) == .noun }
    }

    /// Whether a word completes "it was", as a participle does and a plural or a present-tense verb does not: "separated", not "logins".
    static func isParticiple(_ word: String) -> Bool {
        LexicalClass.tag(ofWordAt: 2, in: ["it", "was", word]) == .verb
    }
}
