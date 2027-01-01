import UttrflowCore
import UttrflowDictionary

/// Writes the model's words in the rules' capitals, because a small model capitalises ordinary words and drops earned capitals.
enum RuledCapitals {
    /// The most word pairs aligned, past which the model's own capitals stand rather than cost the dictation time.
    static let mostPairs = 4_000_000

    /// One word of a text, and whether it opens a sentence or a line.
    private struct Word {
        let token: WordToken
        let shape: WordShape
        let opens: Bool
    }

    /// `answer` with the rules' capital on each everyday word both texts hold at the same place in a sentence.
    static func applied(to answer: String, from ruled: String) -> String {
        let (written, plain) = (words(of: answer), words(of: ruled))
        guard written.count * plain.count < mostPairs else { return answer }
        var text = ""
        var copied = answer.startIndex
        for (index, partner) in pairs(written.map(\.shape.key), plain.map(\.shape.key)) {
            let (word, rule) = (written[index], plain[partner])
            guard word.shape.core != rule.shape.core, word.opens == rule.opens,
                isEveryday(word.shape.core, written: rule.shape.core)
                    || word.opens && !holdsMoreCapitals(word.shape.core, than: rule.shape.core)
            else { continue }
            text += answer[copied..<word.token.range.lowerBound]
            text += word.shape.replacingCore(with: rule.shape.core)
            copied = word.token.range.upperBound
        }
        return text + answer[copied...]
    }

    /// Whether the word is ordinary and names nothing, so the rules know its case as well as the model does.
    private static func isEveryday(_ word: String, written ruled: String) -> Bool {
        GeneralVocabulary.isOrdinary(word) && !LexicalClass.isNameInDictionary(ruled)
    }

    /// Whether the word has a capital past its first letter and the rules' has none, as "API" has beside "Api": a name the rules did not know.
    private static func holdsMoreCapitals(_ word: String, than ruled: String) -> Bool {
        word.dropFirst().contains(where: \.isUppercase) && !ruled.dropFirst().contains(where: \.isUppercase)
    }

    /// The words of a text, each knowing whether a sentence, a colon or a line break came before it.
    private static func words(of text: String) -> [Word] {
        var previous: WordToken?
        return WordTokens.tokens(text, .display).map { token in
            defer { previous = token }
            guard let before = previous else {
                return Word(token: token, shape: WordShape(token.text), opens: true)
            }
            let isNewLine = text[before.range.upperBound..<token.range.lowerBound].contains(
                where: \.isNewline)
            let mark = before.text.last { !"\")'".contains($0) }
            let ends = mark.map { ".?!:".contains($0) } == true
            return Word(token: token, shape: WordShape(token.text), opens: isNewLine || ends)
        }
    }

    /// The places of the longest run of words the two texts share, in order.
    private static func pairs(_ one: [String], _ other: [String]) -> [(Int, Int)] {
        var shared = [[Int]](
            repeating: [Int](repeating: 0, count: other.count + 1), count: one.count + 1)
        for i in one.indices.reversed() {
            for j in other.indices.reversed() {
                shared[i][j] =
                    one[i] == other[j] ? shared[i + 1][j + 1] + 1 : max(shared[i + 1][j], shared[i][j + 1])
            }
        }
        var found: [(Int, Int)] = []
        var (i, j) = (0, 0)
        while i < one.count, j < other.count {
            if one[i] == other[j] {
                found.append((i, j))
                (i, j) = (i + 1, j + 1)
            } else if shared[i + 1][j] >= shared[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return found
    }
}
