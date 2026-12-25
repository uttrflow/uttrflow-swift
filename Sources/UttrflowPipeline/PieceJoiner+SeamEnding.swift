import UttrflowAI
import UttrflowCore

extension PieceJoiner {
    /// Whether the live words at `position` ask for a new line, rather than naming one as in "a new line of shoes".
    static func isLineCommand(at position: Int, in draft: Draft) -> Bool {
        let live = draft.presentIndices
        guard position >= 0, position + 1 < live.count else { return false }
        return draft.shape(at: live[position]).key == "new"
            && draft.shape(at: live[position + 1]).key == "line"
            && !MentionGuard.namesLayout(at: position, spanning: 2, in: draft)
    }

    /// Removes a sentence stop while retaining a final dot owned by the abbreviation itself.
    static func withoutSentenceStop(_ text: String) -> String {
        if let last = WordTokens.words(text, .display).last {
            let shape = WordShape(last)
            if shape.suffix.first == ".", Abbreviations.ownsRegisteredStop(shape.core) { return text }
        }
        return WordShape.withoutTrailingStop(text)
    }
}
