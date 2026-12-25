import Testing
import UttrflowCore

@testable import UttrflowAI

@Suite("A sound-alike the dictation itself names may replace a misheard word", .bug(id: 8494))
struct ContextBackedSwapTests {
    let sut = MeaningPreservationGuard()

    private func heard(_ text: String, score: Double = 0.95, settled: String? = nil) -> Draft {
        Draft(
            words: text.split(separator: " ").map {
                Draft.Word(String($0), evidence: .score(score), settled: String($0) == settled)
            })
    }

    @Test(
        "accepts a misheard word replaced by the sound-alike said elsewhere",
        arguments: [
            ("clear the cache and the cash refills", "Clear the cache and the cache refills."),
            ("the kernel panics so rebuild the colonel", "The kernel panics, so rebuild the kernel."),
            ("the queue is full so drain the cue", "The queue is full, so drain the queue."),
        ])
    func acceptsTopicBackedSwap(said: String, rewritten: String) {
        #expect(sut.verdict(draft: heard(said), rewritten: rewritten).isAccepted)
        #expect(sut.verdict(draft: heard(said, score: 0.3), rewritten: rewritten).isAccepted)
    }

    @Test(
        "accepts a swap whose word was said in the text before this draft, and refuses it without that text")
    func acceptsSwapBackedByEarlierText() {
        let draft = heard("then drain the cue")
        let rewritten = "Then drain the queue."
        #expect(
            sut.verdict(draft: draft, rewritten: rewritten, saidBefore: "The job queue is full.").isAccepted)
        #expect(!sut.verdict(draft: draft, rewritten: rewritten).isAccepted)
    }

    @Test("refuses a swap to a sound-alike the dictation never says")
    func refusesUnbackedSwap() {
        #expect(
            !sut.verdict(draft: heard("we need three things"), rewritten: "We knead three things.").isAccepted
        )
    }

    @Test("refuses a topic-backed swap over a word an override settled")
    func refusesSettledSwap() {
        let draft = heard("clear the cache and the cash refills", settled: "cash")
        #expect(!sut.verdict(draft: draft, rewritten: "Clear the cache and the cache refills.").isAccepted)
    }

    @Test("refuses a swap away from the word said more often, which is the topic")
    func refusesSwapAwayFromTheUsualWord() {
        let draft = heard("count the cash and bank the cash then clear the cache")
        #expect(
            !sut.verdict(draft: draft, rewritten: "Count the cash and bank the cache, then clear the cache.")
                .isAccepted)
    }

    @Test(
        "refuses a swap of a small word, a number, a negation or a name, though both were said",
        arguments: [
            ("their car is over there", "There car is over there."),
            ("we won the cup and one more match", "We one the cup and one more match."),
            ("i know there is no milk", "I no there is no milk."),
            ("there is no milk as you know", "There is know milk as you know."),
            ("we ate at eight", "We eight at eight."),
            ("ask Sean and then Shawn", "Ask Shawn and then Shawn."),
            ("i met Mark at the marc stall", "I met marc at the marc stall."),
        ])
    func refusesProtectedWords(said: String, rewritten: String) {
        #expect(!sut.verdict(draft: heard(said), rewritten: rewritten).isAccepted)
    }

    @Test("never takes one romanised Hindi word for its near-sound neighbour")
    func refusesHindiNeighbours() {
        let said = "main thak gaya hoon par sab theek hai"
        let aligned = RewriteAlignment(kept: said, rewritten: "main theek gaya hoon par sab theek hai")
        #expect(!aligned.changes.isEmpty)
        #expect(MeaningPreservationGuard.contextBacked(heard(said), aligned: aligned).isEmpty)
    }

    @Test("a piece of a dictation is judged with the text said before it, and without it the swap is refused")
    func transformerPassesEarlierText() async throws {
        let engine = GenerativeTextTransformer(
            kind: .foundationModels, model: FakeCleanupModel { _ in "Then drain the queue." })
        func request(after preceding: String?) -> TransformationRequest {
            let text = "then drain the cue"
            let words = text.split(separator: " ").map { TranscribedWord(text: String($0), confidence: 0.95) }
            return TransformationRequest(
                transcription: Transcription(
                    text: text, detectedLanguage: DetectedLanguage(code: .english, confidence: 0.95),
                    segments: [
                        TranscriptionSegment(text: text, start: .zero, end: .seconds(2), words: words)
                    ]),
                scope: .piece, precedingPiece: preceding)
        }
        let told = try await engine.transform(request(after: "The job queue is full."))
        #expect(told.text.contains("queue"))
        await #expect(throws: TransformationError.self) {
            try await engine.transform(request(after: nil))
        }
    }
}
