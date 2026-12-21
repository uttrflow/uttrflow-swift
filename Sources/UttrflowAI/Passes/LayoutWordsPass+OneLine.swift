import UttrflowCore

extension LayoutWordsPass {
    /// Lays every break and item mark on one line, writing the list separator at each boundary between items unless `separated` is false.
    static func joinOnOneLine(_ draft: inout Draft, by pass: PassID, separated: Bool = true) {
        var items: [[Int]] = [[]]
        for index in draft.presentIndices {
            let word = draft.words[index]
            guard word.isLayoutMark else {
                items[items.count - 1].append(index)
                continue
            }
            let label = word.isListMark ? "" : word.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !items[items.count - 1].isEmpty { items.append([]) }
            if label.isEmpty {
                draft.remove(at: index, by: pass)
            } else {
                draft.replace(at: index, with: label, by: pass)
                items[items.count - 1].append(index)
            }
        }
        let filled = items.filter { !$0.isEmpty }
        guard separated else { return }
        // A comma inside an item would blur its edges, so the items are then kept apart with semicolons.
        let holdsComma = filled.contains { item in
            item.dropLast().contains { draft.shape(at: $0).suffix.contains(",") }
        }
        let separator = holdsComma ? ";" : ","
        for item in filled.dropLast() {
            guard let last = item.last, !draft.shape(at: last).endsSentence else { continue }
            draft.replace(at: last, with: WordShape.marked(draft.words[last].text, with: separator), by: pass)
        }
    }

    /// Lays out each sentence and each line as a bulleted item, as "make that a list" asks; nil when there is only one.
    static func listingSentences(_ draft: Draft) -> Draft? {
        var draft = draft
        var starts: [Int] = []
        var opensItem = true
        for index in draft.presentIndices {
            if draft.words[index].isLayoutMark {
                draft.remove(at: index, by: Self.id)
                opensItem = true
                continue
            }
            if opensItem { starts.append(index) }
            opensItem = draft.shape(at: index).endsSentence
        }
        guard starts.count > 1 else { return nil }
        for (offset, start) in starts.enumerated().reversed() {
            draft.insert(offset == 0 ? Draft.bullet : "\n" + Draft.bullet, at: start, by: Self.id)
        }
        return draft
    }
}
