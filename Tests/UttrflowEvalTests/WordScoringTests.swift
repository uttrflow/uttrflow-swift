// The word scoring and the percentile the probes share.
import Testing
@testable import UttrflowEval

@Suite("Word scoring")
struct WordScoringTests {
    @Test("the word error rate compares normalized words")
    func wordErrorRate() {
        #expect(WordScoring.wordErrorRate(hypothesis: "We can, ship.", reference: "we can ship").rate == 0)
        #expect(WordScoring.normalized("Ship!") == "ship")
    }

    @Test("a percentile is a value that was measured")
    func percentile() {
        #expect(NearestRank.percentile([4, 1, 3, 2], 0.5) == 2)
        #expect(NearestRank.percentile([4, 1, 3, 2], 0.95) == 4)
        #expect(NearestRank.percentile([], 0.5) == nil)
    }
}
