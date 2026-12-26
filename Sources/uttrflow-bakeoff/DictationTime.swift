import ArgumentParser
import Foundation
import UttrflowAI
import UttrflowCore
import UttrflowEval
import UttrflowLocalModel

/// Times one local model on the pieces a long dictation is cut into, and scores it on misheard words and long texts. See `Docs/bakeoff.md`.
struct DictationTime: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "dictation-time",
        abstract: "Time one local model on up to 30 s of speech, and score it on words misheard in context."
    )

    @Option(name: .long, help: "Which local model to run: a catalogue or repository name.")
    var model = LocalModel.gemma3.shortName

    func validate() throws {
        guard LocalModel.named(model) != nil else { throw ValidationError("Unknown model '\(model)'.") }
    }

    func run() async throws {
        guard let chosen = LocalModel.named(model) else { return }
        let weights = MLXCandidateScorer(model: chosen)
        try await weights.prepare()
        await weights.release()
        let clock = ContinuousClock()
        let started = clock.now
        try await weights.reload()
        print("Dictation time — \(chosen.shortName), prompt \(PromptBuilder.version)")
        print(RunHeader.current(contextWithheld: false, layers: QualityLayers()).summary)
        print(String(format: "load from disk   %.2fs", started.duration(to: clock.now).inSeconds))

        let local = TextTransformers.local(weights)
        let requests =
            EvaluationCorpus.contextMishearing.map { $0.transformationRequest() }
            + LongDictation.all.flatMap(\.heard).map { TransformationRequest(transcription: $0) }
        let (rows, peak) = await PeakMemory.observed {
            var rows: [DictationTimeRow] = []
            for request in requests {
                await local.warm(for: request.situation)
                let asked = clock.now
                let answer = try? await local.transform(request)
                rows.append(
                    DictationTimeRow(
                        words: WordTokens.words(request.transcription.text, .display).count,
                        seconds: asked.duration(to: clock.now).inSeconds, isAnswered: answer != nil))
            }
            return rows
        }
        for line in DictationTimeReport(rows: rows).lines { print(line) }
        if let peak {
            print(String(format: "peak footprint   %.2f GB", Double(peak.footprintBytes) / 1e9))
        }

        let router = TransformerRouter(
            engines: [local, RuleBasedTransformer()], preference: [.localModel, .rules],
            rulesAlone: .shortReplies)
        let scorer = LongDictationScorer(cleaner: router) { WordForms.sameForm($0, $1) }
        print(
            "\n" + LongDictationReport.texts(await scorer.scoreTexts(), context: await scorer.judgeContext()))
    }
}

/// One piece of speech given to the model.
struct DictationTimeRow: Sendable {
    let words: Int
    let seconds: Double
    /// Whether the model's answer was used; a refused one costs the wait and leaves the piece to the next engine.
    let isAnswered: Bool
}

/// The wait for short pieces and for pieces near 30 s, as printed lines.
struct DictationTimeReport {
    let rows: [DictationTimeRow]

    /// Spoken words in a piece near 30 s: 50 are 20 s at the 150 words a minute the long dictations are laid out at.
    static let longPieceWords = 50

    var lines: [String] {
        let isLong = { (row: DictationTimeRow) in row.words >= Self.longPieceWords }
        return [
            "piece".padded(to: 17) + "n".padded(to: 6) + "used".padded(to: 6) + "p50".padded(to: 8)
                + "p95".padded(to: 8) + "slowest".padded(to: 9) + "within 2s"
        ] + [("short", rows.filter { !isLong($0) }), ("20 to 30 s", rows.filter(isLong))].map(Self.line)
    }

    private static func line(_ name: String, _ slice: [DictationTimeRow]) -> String {
        let times = slice.map(\.seconds)
        let share = { (part: Int) in TidyGateReport.percent(TidyGateReport.share(part, slice.count)) }
        return name.padded(to: 17) + "\(slice.count)".padded(to: 6)
            + share(slice.count(where: \.isAnswered)).padded(to: 6)
            + TidyGateReport.seconds(times, 0.5).padded(to: 8)
            + TidyGateReport.seconds(times, 0.95).padded(to: 8)
            + TidyGateReport.seconds(times, 1).padded(to: 9) + share(times.count { $0 <= 2 })
    }
}
