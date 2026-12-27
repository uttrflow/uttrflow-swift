// Tests that tidying in parts is compared with tidying whole on the same texts, and the difference counted.
import Testing
import UttrflowAI
import UttrflowCore
import UttrflowTestSupport

@testable import UttrflowEval

/// Drops the last word of every part, so each cut costs a word.
private struct DroppingCleaner: TranscriptCleaning {
    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        let words = request.transcription.text.split(separator: " ").dropLast()
        return TransformationResult(text: words.joined(separator: " ") + ".", producedBy: .localModel)
    }
}

@Suite("Tidying in parts against tidying whole")
struct PartSizeComparisonTests {
    private static let two = EvaluationCase(
        id: "two", category: .everyday, spoken: "The cache is quite full. We wait for it now.",
        expected: "The cache is quite full. We wait for it now.")
    private static let one = EvaluationCase(
        id: "one", category: .everyday, spoken: "The cache is full.", expected: "The cache is full.")
    private let comparison = PartSizeComparison(long: [], cases: [Self.two, Self.one]) { $0 == $1 }

    @Test("only texts that sentences would cut are read, and each part is counted")
    func countsParts() async {
        #expect(comparison.cases.map(\.id) == ["two"])
        let whole = await comparison.run("whole", by: DroppingCleaner())
        let parts = await comparison.run("sentences", partsOfAtLeast: 1, by: DroppingCleaner())
        #expect(whole.seconds.count == 1)
        #expect(parts.seconds.count == 2)
        #expect(parts.engines == [.localModel: 2])
        let change = PartSizeComparison.change(from: whole, to: parts)
        #expect(change.deletions == 1)
        #expect(change.cases == 1)
    }

    @Test("the report names the parts, the engine and the words lost against the whole text")
    func reports() async {
        let whole = await comparison.run("whole", by: DroppingCleaner())
        let parts = await comparison.run("sentences", partsOfAtLeast: 1, by: DroppingCleaner())
        let report = PartSizeComparison.report([whole, parts])
        #expect(report.contains("sentences: 2 parts"))
        #expect(report.contains("finished by localModel 2"))
        #expect(report.contains("against whole: 0 words changed, 1 lost, 0 added, 1 texts differ"))
        #expect(PartSizeComparison.report([]).isEmpty)
    }

    @Test("the long dictations are scored on their final text")
    func scoresLongDictations() async throws {
        let long = try #require(LongDictation.all.first)
        let rules = TransformerRouter(
            engines: [RuleBasedTransformer()], preference: [.rules], clock: ManualClock())
        let run = await PartSizeComparison(long: [long], cases: []) { $0 == $1 }
            .run("whole", by: rules)
        #expect(run.long.referenceWords > 500)
        #expect(run.texts[long.id]?.isEmpty == false)
        #expect(run.seconds.count > 1)
    }
}
