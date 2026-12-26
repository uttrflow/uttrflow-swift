// A final text lined up word by word with its reference, and the faults that can be read off the two.
import UttrflowCore

/// The reference and the written words, each knowing the other it lines up with.
struct AlignedText {
    /// Where a technical term stands in the reference.
    struct Place {
        let range: Range<Int>
        /// Whether its capitals are part of its spelling; a term written all lower case may open a sentence.
        let exactly: Bool
    }

    let reference: [SeamScore.Word]
    let written: [SeamScore.Word]
    /// The reference's sentences, each a range of its words.
    let sentences: [Range<Int>]
    /// For each reference word, the written word in its place; nil when it is dropped.
    private let writtenFor: [Int?]
    /// For each written word, the reference word it stands for; nil when it is added.
    private let referenceFor: [Int?]
    /// For each written word, how many reference words came before it.
    private let before: [Int]

    init(reference: [SeamScore.Word], written: [SeamScore.Word]) {
        self.reference = reference
        self.written = written
        var writtenFor: [Int?] = []
        var referenceFor: [Int?] = []
        var before: [Int] = []
        let edits = WordErrorRate.measure(reference: reference.map(\.key), hypothesis: written.map(\.key))
        for operation in edits.alignment {
            switch operation.kind {
            case .match, .substitution:
                before.append(writtenFor.count)
                referenceFor.append(writtenFor.count)
                writtenFor.append(before.count - 1)
            case .deletion: writtenFor.append(nil)
            case .insertion:
                before.append(writtenFor.count)
                referenceFor.append(nil)
            }
        }
        self.writtenFor = writtenFor
        self.referenceFor = referenceFor
        self.before = before
        sentences = Self.sentences(of: reference)
    }

    private static func sentences(of words: [SeamScore.Word]) -> [Range<Int>] {
        var found: [Range<Int>] = []
        var start = 0
        for index in words.indices where SeamScore.endsSentence(words[index].surface) {
            found.append(start..<(index + 1))
            start = index + 1
        }
        return start < words.count ? found + [start..<words.count] : found
    }

    // MARK: Terms

    /// Every place the reference writes `term`, compared by its words' letters and digits.
    func places(of term: String) -> [Place] {
        let wanted = SeamScore.words(term).map(\.key)
        guard !wanted.isEmpty, wanted.count <= reference.count else { return [] }
        let exactly = term != term.lowercased()
        return (0...(reference.count - wanted.count)).compactMap { start in
            let range = start..<(start + wanted.count)
            guard reference[range].map(\.key) == wanted else { return nil }
            return Place(range: range, exactly: exactly)
        }
    }

    /// Whether the output writes the reference words at `range`, edge punctuation aside, with nothing between them.
    func isWritten(_ range: Range<Int>, exactly: Bool) -> Bool {
        let positions = range.compactMap { writtenFor[$0] }
        guard positions.count == range.count,
            zip(positions, positions.dropFirst()).allSatisfy({ $1 == $0 + 1 })
        else { return false }
        return zip(range, positions).allSatisfy { index, position in
            let wanted = Self.trimmed(reference[index].surface)
            let got = Self.trimmed(written[position].surface)
            return exactly ? wanted == got : wanted.lowercased() == got.lowercased()
        }
    }

    static func trimmed(_ surface: String) -> String {
        let edge: (Character) -> Bool = { !$0.isLetter && !$0.isNumber }
        return String(surface.drop(while: edge).reversed().drop(while: edge).reversed())
    }

    // MARK: Words that do not belong

    /// The written words with nothing behind them in the reference sentence they land in.
    func strangeWords(sameForm: FinalTextScore.SameForm) -> [String] {
        let folded = sentences.map { sentence in
            Set(TextNormaliser.standard.words(reference[sentence].map(\.surface).joined(separator: " ")))
        }
        return written.indices.compactMap { index in
            guard !matches(index), let home = sentence(holding: index) else { return nil }
            let word = written[index]
            if TextNormaliser.standard.words(word.surface).allSatisfy(folded[home].contains) { return nil }
            let said = reference[sentences[home]]
            if said.contains(where: { $0.key == word.key || sameForm(word.key, $0.key) }) { return nil }
            // One word written as two, or two written as one, is a spacing fault and not a foreign word.
            let split = said.contains { Self.joins(written[...], into: $0.key, using: index) }
            let joined = said.indices.contains { Self.joins(said, into: word.key, using: $0) }
            return split || joined ? nil : word.surface
        }
    }

    /// Whether a run of two or three of `words` holding the one at `index` spells `whole` once the spaces go.
    private static func joins(
        _ words: ArraySlice<SeamScore.Word>, into whole: String, using index: Int
    ) -> Bool {
        (2...3).contains { length in
            (max(words.startIndex, index - length + 1)...index).contains { start in
                start + length <= words.endIndex
                    && words[start..<(start + length)].map(\.key).joined() == whole
            }
        }
    }

    private func matches(_ index: Int) -> Bool {
        referenceFor[index].map { reference[$0].key == written[index].key } ?? false
    }

    /// The sentence a written word lands in; one added between two goes to the first when it carries that one's stop.
    private func sentence(holding index: Int) -> Int? {
        var place = referenceFor[index] ?? before[index]
        let betweenSentences = referenceFor[index] == nil && place > 0 && endsSentence(at: place - 1)
        if place == reference.count || (betweenSentences && SeamScore.endsSentence(written[index].surface)) {
            place -= 1
        }
        return sentences.firstIndex { $0.contains(place) }
    }

    private func endsSentence(at index: Int) -> Bool { SeamScore.endsSentence(reference[index].surface) }

    // MARK: Sentences

    /// The written words that close a sentence where the reference, past any words dropped there, runs on.
    var falseStops: [String] {
        written.indices.filter { index in
            guard SeamScore.endsSentence(written[index].surface) else { return false }
            var last = referenceFor[index] ?? before[index] - 1
            if last >= 0, endsSentence(at: last) { return false }
            while last + 1 < reference.count, writtenFor[last + 1] == nil {
                last += 1
                if endsSentence(at: last) { return false }
            }
            return true
        }.map { written[$0].surface }
    }

    /// The reference sentences written word for word, with their capitals and final mark and nothing added.
    var cleanSentences: Int {
        let touched = Set(
            written.indices.filter { referenceFor[$0] == nil }.compactMap(sentence(holding:)))
        return sentences.indices.count { index in
            !touched.contains(index)
                && sentences[index].allSatisfy { word in
                    writtenFor[word].map {
                        Self.judged(reference[word].surface) == Self.judged(written[$0].surface)
                    } ?? false
                }
        }
    }

    /// The word as an edit would be judged: commas, colons, quotes and dashes at its edges are a choice, not a fault.
    private static func judged(_ surface: String) -> String {
        guard SeamScore.endsSentence(surface), let mark = surface.last(where: { ".!?".contains($0) }) else {
            return trimmed(surface)
        }
        return trimmed(surface) + String(mark)
    }
}
