// Tests that each of the five measures counts its own fault and none of the others' correct text.
import Testing

@testable import UttrflowEval

@Suite("Final text score")
struct FinalTextScoreTests {
    private let reference =
        "We moved the cache to Redis. The checkout service reads user_id from it, and it is fast."
    private let terms = ["Redis", "cache", "checkout service", "user_id"]

    private func score(_ output: String) -> FinalTextScore {
        FinalTextScore.measure(output, against: reference, terms: terms) { word, other in
            word + "s" == other || other + "s" == word
        }
    }

    @Test("the reference itself has no fault")
    func perfect() {
        let tally = score(reference).tally
        #expect(tally.wordErrors == 0)
        #expect(tally.terms == 4)
        #expect(tally.wrongTerms == 0)
        #expect(tally.strangeWords == 0)
        #expect(tally.falseStops == 0)
        #expect(tally.sentences == 2)
        #expect(tally.cleanSentences == 2)
        #expect(tally.referenceWords == 17)
    }

    @Test("a sound-alike term is a wrong term, a foreign word and a sentence to edit")
    func misheardTerm() {
        let measured = score(
            "We moved the cash to Redis. The checkout service reads user_id from it, and it is fast.")
        #expect(measured.wrongTerms == ["cache"])
        #expect(measured.strangeWords == ["cash"])
        #expect(measured.tally.wordErrors == 1)
        #expect(measured.tally.cleanSentences == 1)
    }

    @Test("a term's capitals are its spelling, and an all lower case term may open a sentence")
    func termCapitals() {
        let measured = score(
            "We moved the Cache to redis. The checkout service reads user_id from it, and it is fast.")
        #expect(measured.wrongTerms == ["Redis"])
        #expect(measured.tally.wordErrors == 0)
        #expect(measured.strangeWords.isEmpty)
    }

    @Test("a term split in two, or with a word put inside it, is wrong but not foreign")
    func splitTerm() {
        let split = score(
            "We moved the cache to Redis. The checkout service reads user id from it, and it is fast.")
        #expect(split.wrongTerms == ["user_id"])
        #expect(split.strangeWords.isEmpty)
        let parted = score(
            "We moved the cache to Redis. The checkout um service reads user_id from it, and it is fast.")
        #expect(parted.wrongTerms == ["checkout service"])
        #expect(parted.strangeWords == ["um"])
    }

    @Test("two reference words written as one are not foreign, nor is another form of a word there")
    func joinedAndInflected() {
        let measured = score(
            "We moved the cache to Redis. The checkoutservice read user_id from it, and it is fast.")
        #expect(measured.strangeWords.isEmpty)
        #expect(measured.tally.wordErrors > 0)
    }

    @Test("words of two sentences written as one are foreign to both")
    func joinedAcrossSentences() {
        let measured = FinalTextScore.measure(
            "We checkout. Comes smoke.", against: "We check. Out comes smoke.", terms: [])
        #expect(measured.strangeWords == ["checkout."])
    }

    @Test("a stop inside a sentence is false, and one after a dropped ending is not")
    func falseStops() {
        let measured = score("We moved. The cache to Redis. The checkout service reads user_id from it.")
        #expect(measured.falseStops == ["moved."])
        #expect(measured.tally.falseStops == 1)
        #expect(measured.tally.cleanSentences == 0)
    }

    @Test("an added word belongs to the sentence whose stop it carries, else to the next")
    func addedBetweenSentences() {
        let after = score(
            "We moved the cache to Redis okay. The checkout service reads user_id from it, and it is fast.")
        #expect(after.strangeWords == ["okay."])
        #expect(after.tally.cleanSentences == 1)
        let before = score(
            "We moved the cache to Redis. Okay the checkout service reads user_id from it, and it is fast.")
        #expect(before.strangeWords == ["Okay"])
        #expect(before.falseStops.isEmpty)
        #expect(before.tally.cleanSentences == 1)
    }

    @Test("a comma moved is no edit, and a lost question mark is")
    func punctuation() {
        let comma = FinalTextScore.measure("So we wait here.", against: "So, we wait here.", terms: [])
        #expect(comma.tally.cleanSentences == 1)
        let question = FinalTextScore.measure("Can we wait.", against: "Can we wait?", terms: [])
        #expect(question.tally.cleanSentences == 0)
        #expect(question.falseStops.isEmpty)
    }

    @Test("nothing inserted loses every word, term and sentence")
    func empty() {
        let tally = score("").tally
        #expect(tally.wordErrorRate == 1)
        #expect(tally.wrongTermShare == 1)
        #expect(tally.cleanSentenceShare == 0)
        #expect(FinalTextTally().wordErrorRate == 0)
    }

    @Test(
        "a reference with no final stop still ends its last sentence, and a longer term than the text is absent"
    )
    func unfinishedReference() {
        let measured = FinalTextScore.measure(
            "Run it now", against: "Run it now", terms: ["a much longer term", "--"])
        #expect(measured.tally.sentences == 1)
        #expect(measured.tally.cleanSentences == 1)
        #expect(measured.tally.terms == 0)
        #expect(FinalTextScore.measure("um", against: "", terms: []).strangeWords.isEmpty)
    }

    @Test("tallies add up count by count")
    func addition() {
        let one = score("We moved the cash to Redis.").tally
        let sum = one + one
        #expect(sum.wordErrors == 2 * one.wordErrors)
        #expect(sum.cleanSentences == 2 * one.cleanSentences)
        #expect(sum.wordErrorRate == one.wordErrorRate)
        #expect(sum.strangeWordsPerHundred == one.strangeWordsPerHundred)
    }
}
