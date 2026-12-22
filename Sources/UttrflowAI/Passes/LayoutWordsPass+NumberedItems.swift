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
            copulaRuns(in: live, of: draft).joined().contains(live[position - 1])
        else { return nil }
        return (number.value, number.count + 1)
    }

    /// Lists a series whose items each open "number … is", over text whose pieces were cleaned too short to show it.
    package static func layOutCopulaSeries(_ draft: inout Draft) {
        var live = draft.presentIndices
        let runs = copulaRuns(in: live, of: draft)
        let series = Set(runs.joined())
        let labels = runs.reduce(into: [Int: Int]()) { labels, run in
            labels.merge(repeatedLabels(before: run, in: live, of: draft)) { first, _ in first }
        }
        var position = 0
        while position < live.count {
            defer { position += 1 }
            guard series.contains(live[position]), draft.shape(at: live[position]).key == numbering,
                let number = spokenNumber(at: position + 1, in: live, of: draft),
                isCopula(after: number.count, from: position + 1, in: live, of: draft),
                position + number.count + 2 < live.count
            else { continue }
            let label = labels[live[position]]
            let opening = label == nil ? position : position - 1
            if opening > 0 {
                let before = live[opening - 1]
                draft.replace(
                    at: before, with: WordShape.withoutTrailingStop(draft.words[before].text), by: id)
            }
            let marker: Range<Int>
            if let label {
                writeLabelled(&draft, label: label, value: number.value, in: live)
                draft.words[label].breakEvidence = .spokenCommand
                marker = position..<position + number.count + 2
            } else {
                let lineBreak = position == 0 ? "" : "\n"
                draft.replace(at: live[position], with: "\(lineBreak)\(number.value). ", by: id)
                draft.words[live[position]].breakEvidence = .spokenCommand
                marker = position + 1..<position + number.count + 2
            }
            for index in live[marker] { draft.remove(at: index, by: id) }
            live.removeSubrange(marker)
            guard label == nil else { continue }
            let head = live[position + 1]
            draft.replace(at: head, with: WordShape.capitalised(draft.words[head].text), by: id)
        }
        guard !series.isEmpty, let last = live.last else { return }
        draft.replace(at: last, with: WordShape.withoutTrailingStop(draft.words[last].text), by: id)
    }

    /// Writes a repeated label and its number as the mark of one item.
    static func writeLabelled(_ draft: inout Draft, label: Int, value: Int, in live: [Int]) {
        let text = WordShape.capitalised(draft.shape(at: label).core)
        // At the head of the text a labelled item has no line to break from, as a numbered item has none.
        let lineBreak = live.first == label ? "" : "\n"
        draft.replace(at: label, with: "\(lineBreak)\(text) \(value)\(Draft.labelStop)", by: id)
    }

    /// The label each item of a run repeats before its number, keyed by the word opening the item.
    private static func repeatedLabels(before run: [Int], in live: [Int], of draft: Draft) -> [Int: Int] {
        let labels = run.compactMap { marker -> Int? in
            guard let position = live.firstIndex(of: marker), position > 0,
                !draft.shape(at: live[position - 1]).endsSentence
            else { return nil }
            return live[position - 1]
        }
        guard labels.count == run.count, Set(labels.map { draft.shape(at: $0).key }).count == 1 else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: zip(run, labels))
    }

    /// Whether the label before each later "number" repeats with the same word before it, so the label is the tail of a longer phrase.
    static func repeatsPhrase(before markers: [Int], in live: [Int], of draft: Draft) -> Bool {
        let pairs = markers.dropFirst().map { marker -> [String]? in
            guard let position = live.firstIndex(of: marker), position > 1,
                !draft.shape(at: live[position - 1]).endsSentence,
                !draft.shape(at: live[position - 2]).endsSentence
            else { return nil }
            return [draft.shape(at: live[position - 1]).key, draft.shape(at: live[position - 2]).key]
        }
        return pairs.count > 1 && pairs[0] != nil && Set(pairs.map { $0 ?? [] }).count == 1
    }

    /// The words that open the items of each run of three or more counted up from one in the order said.
    private static func copulaRuns(in live: [Int], of draft: Draft) -> [[Int]] {
        var runs: [[Int]] = []
        var run: [Int] = []
        func close() {
            if run.count >= shortestCopulaSeries, !repeatsPhrase(before: run, in: live, of: draft) {
                runs.append(run)
            }
            run = []
        }
        for position in live.indices {
            guard let value = countedValue(at: position, in: live, of: draft) else { continue }
            if value != run.count + 1 { close() }
            if value == run.count + 1 { run.append(live[position]) }
        }
        close()
        return runs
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
        // A number named inside a sentence, "the number one is missing", is a mention and no item.
        guard
            position == 0 || draft.shape(at: live[position - 1]).endsSentence
                || asksForLayout(at: position, spanning: number.count + 1, in: live, of: draft)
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
