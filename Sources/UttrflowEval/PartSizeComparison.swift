// The same transcripts tidied whole and in smaller parts by one cleaner, so what the smaller parts cost is counted. See `Docs/cleanup-design.md` §7.
import Foundation
import Synchronization
package import UttrflowCore
import UttrflowPipeline

/// What one way of cutting the text gave over the whole corpus.
package struct PartSizeRun: Sendable {
    package let name: String
    /// The final text of each case, by id.
    package fileprivate(set) var texts: [String: String] = [:]
    /// The long dictations' measures added up.
    package fileprivate(set) var long = FinalTextTally()
    package fileprivate(set) var passed: Set<String> = []
    /// How long each part took, in seconds.
    package fileprivate(set) var seconds: [Double] = []
    /// How many parts each engine finished, so a model that fell back to the rules is not read as the model.
    package fileprivate(set) var engines: [TransformerKind: Int] = [:]
}

/// Tidies the long dictations and the corpus cases once per way of cutting the text.
package struct PartSizeComparison: Sendable {
    let long: [LongDictation]
    let cases: [EvaluationCase]
    private let sameForm: FinalTextScore.SameForm

    /// Scores every long dictation, and every corpus case with more than one sentence, since the rest are never cut.
    package init(
        long: [LongDictation] = LongDictation.all, cases: [EvaluationCase] = EvaluationCorpus.all,
        sameForm: @escaping FinalTextScore.SameForm
    ) {
        self.long = long
        self.cases = cases.filter {
            TextParts.sentences(ofAtLeast: 1).isCut(WordTokens.words($0.spoken, .display))
        }
        self.sameForm = sameForm
    }

    /// One run with parts of at least `least` words, or, with none given, cut as a dictation is.
    package func run(
        _ name: String, partsOfAtLeast least: Int? = nil, by cleaner: any TranscriptCleaning
    ) async -> PartSizeRun {
        let timed = TimedCleaner(cleaner)
        let pipeline = LayerAblation.recordedChain(
            QualityLayers(), DictationReplay.emptyDictionary, { _ in [] }, timed)
        await pipeline.tidy(in: least.map(TextParts.sentences) ?? .standard)
        var run = PartSizeRun(name: name)
        for dictation in long {
            let text = await pipeline.clean(dictation.heard, seeing: .unknown).text ?? ""
            run.texts[dictation.id] = text
            let score = FinalTextScore.measure(
                text, against: dictation.written, terms: dictation.terms, sameForm: sameForm)
            run.long = run.long + score.tally
        }
        for testCase in cases {
            let text = await pipeline.clean([testCase.transcription], seeing: testCase.context).text ?? ""
            run.texts[testCase.id] = text
            if Scorer.score(text, against: testCase).passed { run.passed.insert(testCase.id) }
        }
        (run.seconds, run.engines) = timed.measured
        return run
    }

    /// One line per run and measure, each run after the first also counted against the first's words.
    package static func report(_ runs: [PartSizeRun]) -> String {
        guard let whole = runs.first else { return "" }
        return runs.map { run in
            var lines = ["\(run.name): \(run.seconds.count) parts, " + times(run.seconds)]
            lines.append("  finished by " + engines(run.engines))
            lines.append(
                "  long dictations, \(run.long.referenceWords) words: "
                    + run.long.faults.map { "\($0.name) \($0.count)" }.joined(separator: ", "))
            lines.append("  corpus cases passed: \(run.passed.count)")
            if run.name != whole.name {
                let words = change(from: whole, to: run)
                lines.append(
                    "  against \(whole.name): \(words.substitutions) words changed, \(words.deletions) lost, "
                        + "\(words.insertions) added, \(words.cases) texts differ")
                lines.append(listed("newly failing", whole.passed.subtracting(run.passed)))
                lines.append(listed("newly passing", run.passed.subtracting(whole.passed)))
            }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    private static func listed(_ title: String, _ ids: Set<String>) -> String {
        "  \(title): \(ids.count)" + ids.sorted().map { "\n    \($0)" }.joined()
    }

    private static func engines(_ counts: [TransformerKind: Int]) -> String {
        counts.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue) \($0.value)" }
            .joined(separator: ", ")
    }

    private static func times(_ seconds: [Double]) -> String {
        let sorted = seconds.sorted()
        guard let slowest = sorted.last else { return "none timed" }
        return String(
            format: "%.3f s in the middle, %.3f s at the 95th percentile, %.3f s slowest",
            sorted[sorted.count / 2], sorted[sorted.count * 95 / 100], slowest)
    }

    /// The words that differ between two runs, compared without marks or capitals, and the texts that differ at all.
    static func change(
        from whole: PartSizeRun, to run: PartSizeRun
    ) -> (substitutions: Int, deletions: Int, insertions: Int, cases: Int) {
        whole.texts.reduce(into: (0, 0, 0, 0)) { sum, text in
            let other = run.texts[text.key] ?? ""
            guard other != text.value else { return }
            let edits = WordErrorRate.measure(
                reference: TextNormaliser.standard.words(text.value),
                hypothesis: TextNormaliser.standard.words(other))
            sum.0 += edits.substitutions
            sum.1 += edits.deletions
            sum.2 += edits.insertions
            sum.3 += 1
        }
    }
}

/// Times each part a cleaner is given and counts who finished it.
private final class TimedCleaner: TranscriptCleaning {
    private let cleaner: any TranscriptCleaning
    private let kept = Mutex<(seconds: [Double], engines: [TransformerKind: Int])>(([], [:]))

    init(_ cleaner: any TranscriptCleaning) { self.cleaner = cleaner }

    var measured: (seconds: [Double], engines: [TransformerKind: Int]) { kept.withLock { $0 } }
    var cleaningSteps: CleaningSteps { cleaner.cleaningSteps }

    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        let clock = ContinuousClock()
        let start = clock.now
        let result = try await cleaner.clean(request)
        let spent = start.duration(to: clock.now).inSeconds
        kept.withLock {
            $0.seconds.append(spent)
            $0.engines[result.producedBy, default: 0] += 1
        }
        return result
    }

    func warm(for situation: Situation?) async { await cleaner.warm(for: situation) }

    func finishMessage(_ text: String, for request: TransformationRequest) async -> String {
        await cleaner.finishMessage(text, for: request)
    }

    func reserveFinalPiece(_ situation: Situation?) async { await cleaner.reserveFinalPiece(situation) }
}
