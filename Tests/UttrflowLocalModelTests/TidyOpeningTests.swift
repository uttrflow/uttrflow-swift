import Testing
import UttrflowAI

@testable import UttrflowLocalModel

extension MLXCandidateScorer {
    /// Holds a clean-up prompt as read, with no model state behind it.
    fileprivate func holdTidyOpening(_ prompt: ModelPrompt) {
        tidyOpening = TidyOpening(prompt: prompt, read: WarmInstructions(tokens: [1, 2], cache: []))
    }

    fileprivate var heldTidyPrompt: ModelPrompt? { tidyOpening?.prompt }
}

@Suite("Keeping the clean-up prompt between the pieces of a dictation")
struct TidyOpeningTests {
    private func scorer() -> MLXCandidateScorer {
        MLXCandidateScorer(
            model: .gemma3, maximumTokens: 16,
            bufferCache: BufferCacheControl(hold: {}, clear: {}))
    }

    @Test("only the words past the prompt already read are left to read")
    func readsOnlyTheWords() {
        #expect(MLXCandidateScorer.unread(of: [1, 2, 3, 4, 5], after: [1, 2, 3]) == [4, 5])
    }

    @Test("a prompt that opens another way, or goes no further, is read whole")
    func readsWholeWhenTheOpeningDiffers() {
        #expect(MLXCandidateScorer.unread(of: [1, 9, 3, 4], after: [1, 2, 3]) == nil)
        #expect(MLXCandidateScorer.unread(of: [1, 2, 3], after: [1, 2, 3]) == nil)
        #expect(MLXCandidateScorer.unread(of: [1, 2], after: [1, 2, 3]) == nil)
    }

    @Test("forgetting and releasing the weights both drop the prompt that was read")
    func dropsTheReading() async {
        let prompt = ModelPrompt(rules: "Preserve the words.", examples: [])
        let forgotten = scorer()
        await forgotten.holdTidyOpening(prompt)
        #expect(await forgotten.heldTidyPrompt == prompt)
        await forgotten.forgetEverything()
        #expect(await forgotten.heldTidyPrompt == nil)

        let released = scorer()
        await released.holdTidyOpening(prompt)
        await released.release()
        #expect(await released.heldTidyPrompt == nil)
    }
}
