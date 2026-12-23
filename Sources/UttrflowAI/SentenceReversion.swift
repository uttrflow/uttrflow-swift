import UttrflowCore

/// Puts the speaker's own words back over each rewritten sentence that changed them, so one bad sentence does not cost the rest.
enum SentenceReversion {
    /// The answer with its few refused sentences replaced, or `nil` when there is nothing safe to rescue.
    static func reverting(_ rewritten: String, to kept: String) -> String? {
        let alignment = RewriteAlignment(kept: kept, rewritten: rewritten)
        guard let keptWords = Words(kept, tokens: alignment.kept.count),
            let writtenWords = Words(rewritten, tokens: alignment.rewritten.count)
        else { return nil }
        let cuts = boundaries(in: alignment, kept: keptWords, written: writtenWords)
        var sentences: [String] = []
        var separators: [String] = []
        var refused = 0
        var refusedWords = 0
        for (from, to) in zip(cuts, cuts.dropFirst()) {
            let said = keptWords.text(from: from.kept, to: to.kept)
            let answer = writtenWords.text(from: from.written, to: to.written)
            separators.append(writtenWords.separator(before: from.written))
            if isFaithful(answer, to: said) {
                sentences.append(answer)
            } else {
                refused += 1
                refusedWords += to.kept - from.kept
                sentences.append(closed(said, unlessLast: to.written == alignment.rewritten.count))
            }
        }
        // Only a long answer with a small part wrong is rescued; a short or mostly wrong one is refused whole.
        guard sentences.count >= 3, refused > 0, refusedWords * 3 <= alignment.kept.count else { return nil }
        return zip(separators, sentences).map { $0 + $1 }.joined()
    }

    private static func isFaithful(_ answer: String, to said: String) -> Bool {
        MeaningPreservationGuard.numberVerdict(original: said, rewritten: answer).isAccepted
            && MeaningPreservationGuard.grammarVerdict(kept: said, rewritten: answer).isAccepted
    }

    private static func closed(_ sentence: String, unlessLast isLast: Bool) -> String {
        guard !isLast, let last = sentence.last, !".?!".contains(last) else { return sentence }
        return (last == "," ? String(sentence.dropLast()) : sentence) + "."
    }

    /// The places both texts can be cut: each rewritten sentence start whose kept place the alignment knows exactly.
    private static func boundaries(
        in alignment: RewriteAlignment, kept: Words, written: Words
    ) -> [(kept: Int, written: Int)] {
        var cuts: [(kept: Int, written: Int)] = [(0, 0)]
        for index in alignment.rewritten.indices.dropFirst() where alignment.rewritten[index].startsSentence {
            guard let place = keptPlace(of: index, in: alignment), place > cuts[cuts.count - 1].kept,
                kept.startsWord(at: place), written.startsWord(at: index)
            else { continue }
            cuts.append((place, index))
        }
        cuts.append((alignment.kept.count, alignment.rewritten.count))
        return cuts
    }

    /// Where the rewritten word at `index` stands among the kept words, unless it is inside a changed run.
    private static func keptPlace(of index: Int, in alignment: RewriteAlignment) -> Int? {
        var drift = 0
        for change in alignment.changes {
            if index < change.rewritten.lowerBound { break }
            if index == change.rewritten.lowerBound { return change.kept.lowerBound }
            if index < change.rewritten.upperBound { return nil }
            drift = change.kept.upperBound - change.rewritten.upperBound
        }
        return index + drift
    }

    /// A text's written words, addressed by the grammar token each one opens.
    private struct Words {
        private let source: String
        private let words: [WordToken]
        private let start: [Int: Int]

        init?(_ text: String, tokens: Int) {
            source = text
            words = WordTokens.tokens(text, .display)
            var start: [Int: Int] = [:]
            var token = 0
            for (index, word) in words.enumerated() {
                if start[token] == nil { start[token] = index }
                token += MeaningPreservationGuard.grammarTokens(word.text).count
            }
            // Words that read as one token together would shift every later place, so nothing is cut.
            guard token == tokens else { return nil }
            start[token] = words.count
            self.start = start
        }

        func startsWord(at token: Int) -> Bool { start[token] != nil }

        /// The words between two tokens with the line breaks and spaces written among them.
        func text(from: Int, to: Int) -> String {
            let range = span(from: from, to: to)
            guard !range.isEmpty else { return "" }
            return String(
                source[
                    words[range.lowerBound].range.lowerBound..<words[range.upperBound - 1].range.upperBound])
        }

        /// What was written between the words before the token and the word it opens.
        func separator(before token: Int) -> String {
            let index = span(from: token, to: token).lowerBound
            guard index > 0, index < words.count else { return "" }
            return String(source[words[index - 1].range.upperBound..<words[index].range.lowerBound])
        }

        private func span(from: Int, to: Int) -> Range<Int> {
            let lower = from == 0 ? 0 : start[from] ?? words.count
            return lower..<max(lower, start[to] ?? words.count)
        }
    }
}
