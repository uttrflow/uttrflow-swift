package import UttrflowCore

extension LayoutWordsPass {
    static let numbering = "number"

    /// The copula a speaker may put between the number of an item and the item itself.
    private static let copula = "is"

    /// The fewest consecutive items from one that show a number said before "is" opens an item, not a clause.
    private static let shortestCopulaSeries = 3

    /// Auxiliaries that open the predicate of a clause; "do" and "have" are left out since a list item can open on them as a command.
    static let predicateOpeners = FunctionWords.auxiliaries.subtracting(["do", "have"])

    /// Whether a numbered item opens at `position` and the item after it is said later, so the words are a list.
    static func opensList(at position: Int, in live: [Int], of draft: Draft) -> Bool {
        guard let value = itemValue(at: position, in: live, of: draft), value < Int.max else { return false }
        return live.indices.contains { $0 > position && itemValue(at: $0, in: live, of: draft) == value + 1 }
    }

    /// The number of the item "number" opens at `position`, or nil where no item opens.
    static func itemValue(at position: Int, in live: [Int], of draft: Draft) -> Int? {
        guard live.indices.contains(position), draft.shape(at: live[position]).key == numbering,
            position + 1 < live.count
        else { return nil }
        return itemNumber(at: position + 1, in: live, of: draft)?.value
    }

    /// The item number, spoken or already a numeral, and how many words it took. A number said straight before a copula or an auxiliary is the subject of a clause, not a marker. See `Docs/cleanup.md`.
    static func itemNumber(at position: Int, in live: [Int], of draft: Draft) -> (value: Int, count: Int)? {
        // A mark an earlier run wrote is a laid-out item, not a numeral said after "number".
        guard live.indices.contains(position), !draft.words[live[position]].isLayoutMark,
            let number = spokenNumber(at: position, in: live, of: draft)
        else { return nil }
        guard opensPredicate(after: number.count, from: position, in: live, of: draft) else { return number }
        // "is" only introduces the item inside a long enough series, and then belongs to the marker.
        guard isCopula(after: number.count, from: position, in: live, of: draft), position > 0,
            copulaSeries(in: live, of: draft).contains(live[position - 1])
        else { return nil }
        return (number.value, number.count + 1)
    }

    /// Lists a series whose items each open "number … is", over text whose pieces were cleaned too short to show it.
    package static func layOutCopulaSeries(_ draft: inout Draft) {
        var live = draft.presentIndices
        let series = copulaSeries(in: live, of: draft)
        var position = 0
        while position < live.count {
            defer { position += 1 }
            guard series.contains(live[position]), draft.shape(at: live[position]).key == numbering,
                let number = spokenNumber(at: position + 1, in: live, of: draft),
                isCopula(after: number.count, from: position + 1, in: live, of: draft),
                position + number.count + 2 < live.count
            else { continue }
            if position > 0 {
                let before = live[position - 1]
                draft.replace(
                    at: before, with: WordShape.withoutTrailingStop(draft.words[before].text), by: id)
            }
            let lineBreak = position == 0 ? "" : "\n"
            draft.replace(at: live[position], with: "\(lineBreak)\(number.value). ", by: id)
            draft.words[live[position]].breakEvidence = .spokenCommand
            let marker = position + 1..<position + number.count + 2
            for index in live[marker] { draft.remove(at: index, by: id) }
            live.removeSubrange(marker)
            let head = live[position + 1]
            draft.replace(at: head, with: WordShape.capitalised(draft.words[head].text), by: id)
        }
        guard !series.isEmpty, let last = live.last else { return }
        draft.replace(at: last, with: WordShape.withoutTrailingStop(draft.words[last].text), by: id)
    }

    /// The words that open the items of a run of three or more counted up from one in the order said.
    private static func copulaSeries(in live: [Int], of draft: Draft) -> Set<Int> {
        var series: Set<Int> = []
        var run: [Int] = []
        func close() {
            if run.count >= shortestCopulaSeries { series.formUnion(run) }
            run = []
        }
        for position in live.indices {
            guard let value = countedValue(at: position, in: live, of: draft) else { continue }
            if value != run.count + 1 { close() }
            if value == run.count + 1 { run.append(live[position]) }
        }
        close()
        return series
    }

    /// The number an item at `position` counts, whether it is still spoken or already laid out.
    private static func countedValue(at position: Int, in live: [Int], of draft: Draft) -> Int? {
        let word = draft.words[live[position]]
        if word.isListMark || word.isLabelledItemMark { return Int(word.text.filter(\.isNumber)) }
        guard draft.shape(at: live[position]).key == numbering, position + 1 < live.count,
            let number = spokenNumber(at: position + 1, in: live, of: draft)
        else { return nil }
        // A clause on any other predicate is no item, so its number cannot join the series.
        guard
            !opensPredicate(after: number.count, from: position + 1, in: live, of: draft)
                || isCopula(after: number.count, from: position + 1, in: live, of: draft)
        else { return nil }
        return number.value
    }

    private static func opensPredicate(
        after count: Int, from position: Int, in live: [Int], of draft: Draft
    )
        -> Bool
    {
        let next = position + count
        return live.indices.contains(next) && predicateOpeners.contains(draft.shape(at: live[next]).key)
    }

    /// Whether "is" follows the number inside its own sentence.
    private static func isCopula(
        after count: Int, from position: Int, in live: [Int], of draft: Draft
    ) -> Bool {
        let next = position + count
        return live.indices.contains(next) && draft.shape(at: live[next]).key == copula
            && !draft.shape(at: live[next - 1]).endsSentence
    }

    private static func spokenNumber(
        at position: Int, in live: [Int], of draft: Draft
    )
        -> (value: Int, count: Int)?
    {
        guard live.indices.contains(position) else { return nil }
        let key = draft.shape(at: live[position]).key
        if let digits = NumberWords.digits(key) {
            guard let value = Int(digits), value > 0 else { return nil }
            return (value, 1)
        }
        let keys = live[draft.sentenceRun(from: position, in: live)].map { draft.shape(at: $0).key }
        guard let spoken = NumberWords.cardinal(keys[...]), spoken.value > 0 else { return nil }
        return spoken
    }
}
