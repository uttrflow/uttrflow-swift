// Tests that a long dictation cut at its pauses is written with no seam artefact the one-pass text lacks.
import Testing
import UttrflowAI
import UttrflowCore
import UttrflowPipeline
import UttrflowTestSupport

@testable import UttrflowEval

@Suite("Long-form seams: a dictation cut at each pause writes the whole's stops, capitals and words")
struct LongFormSeamTests {
    static let paused = EvaluationCorpus.longForm.filter { !$0.pausedAfter.isEmpty }

    @Test("each paused case's seams score nothing against it cleaned as one piece", arguments: paused)
    func seamsScoreNothing(_ testCase: EvaluationCase) async {
        let score = await Self.score(testCase)
        #expect(score.total == SeamTally(), "\(testCase.id): \(score.seams)")
    }

    /// The case's words cut after each paused word, written by the rules engine, scored against the uncut case.
    static func score(_ testCase: EvaluationCase) async -> SeamScore {
        let pipeline = DictationPipeline(
            capture: FakeAudioCaptureEngine(), speech: FakeSpeechEngine(),
            cleaner: TransformerRouter(
                engines: [RuleBasedTransformer()], preference: [.rules], clock: ManualClock()),
            context: FakeContextEngine(), inserter: FakeTextInserter(), clock: ManualClock())
        let words = testCase.spoken.split(whereSeparator: \.isWhitespace).map(String.init)
        var pieces: [Transcription] = []
        var start = 0
        for end in testCase.pausedAfter.sorted().map({ $0 + 1 }) + [words.count] where end > start {
            pieces.append(Transcription(text: words[start..<end].joined(separator: " ")))
            start = end
        }
        let whole = await pipeline.clean([Transcription(text: testCase.spoken)], seeing: testCase.context)
        let joined = await pipeline.clean(pieces, seeing: testCase.context)
        return SeamScore(whole: whole.text ?? "", written: joined.text ?? "", pieces: joined.pieces)
    }
}
