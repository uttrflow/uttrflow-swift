import Testing
import UttrflowCore

@testable import UttrflowAI

@Suite("A sound-alike the dictation itself names may replace a misheard word")
struct ContextBackedSwapTests {
    let sut = MeaningPreservationGuard()

    private func heard(_ text: String, score: Double = 0.95, settled: String? = nil) -> Draft {
        Draft(
            words: text.split(separator: " ").map {
                Draft.Word(String($0), evidence: .score(score), settled: String($0) == settled)
            })
    }

    @Test("accepts a swap to a sound-alike said elsewhere in the dictation")
    func acceptsTopicBackedSwap() {
        let draft = heard("we knead flour and we need water")
        #expect(sut.verdict(draft: draft, rewritten: "We knead flour and we knead water.").isAccepted)
    }

    @Test("refuses a swap to a sound-alike the dictation never says")
    func refusesUnbackedSwap() {
        #expect(
            !sut.verdict(draft: heard("we need three things"), rewritten: "We knead three things.").isAccepted
        )
    }

    @Test("refuses a topic-backed swap over a word an override settled")
    func refusesSettledSwap() {
        let draft = heard("we knead flour and we need water", settled: "need")
        #expect(!sut.verdict(draft: draft, rewritten: "We knead flour and we knead water.").isAccepted)
    }

    @Test("accepts a misheard term replaced by the term said earlier")
    func acceptsNonHomophoneTopicSwap() {
        let draft = heard("clear the cache and the cash refills")
        #expect(sut.verdict(draft: draft, rewritten: "Clear the cache and the cache refills.").isAccepted)
    }
}
