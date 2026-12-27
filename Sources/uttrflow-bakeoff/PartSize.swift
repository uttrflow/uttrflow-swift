import ArgumentParser
import Foundation
import UttrflowAI
import UttrflowCore
import UttrflowEval
import UttrflowLocalModel

/// Compares one engine tidying whole texts with the same engine tidying them sentence by sentence. See `Docs/cleanup-design.md` §7.
struct PartSize: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "part-size",
        abstract: "Tidy the same texts whole and in smaller parts, and count what the smaller parts change."
    )

    @Option(
        name: .long,
        help:
            "rules, apple (nothing to download), or a local model's name, which downloads it when it is absent."
    )
    var engine = "apple"

    @Option(name: .long, help: "The least words in a part, one run each; 1 is sentence by sentence.")
    var least = "1,25,50"

    @Option(name: .long, help: "Read only the first this many corpus cases; 0 reads all of them.")
    var limit = 0

    func run() async throws {
        let sizes = least.split(separator: ",").compactMap { Int($0) }.filter { $0 > 0 }
        guard !sizes.isEmpty else { throw ValidationError("--least takes whole numbers, such as 1,25,50.") }
        let cleaner = try await cleaner()
        let cases = limit > 0 ? Array(EvaluationCorpus.all.prefix(limit)) : EvaluationCorpus.all
        let comparison = PartSizeComparison(cases: cases) { WordForms.sameForm($0, $1) }
        print("Part size, engine \(engine), prompt \(PromptBuilder.version)")
        if engine == "rules" { print("Rules alone: this says nothing about a language model's quality.") }
        var runs = [await comparison.run("whole", by: cleaner)]
        for size in sizes {
            let name = size == 1 ? "sentences" : "\(size) words"
            runs.append(await comparison.run(name, partsOfAtLeast: size, by: cleaner))
        }
        print(PartSizeComparison.report(runs))
    }

    /// The router the app uses, with the named engine first and the rules behind it.
    private func cleaner() async throws -> any TranscriptCleaning {
        var configuration = EngineConfiguration.default
        switch engine {
        case "rules":
            configuration.transformerPreference = [.rules]
            return TextTransformers.router(configuration: configuration)
        case "apple":
            configuration.transformerPreference = [.foundationModels, .rules]
            let router = TextTransformers.router(configuration: configuration)
            let sample = TransformationRequest(transcription: Transcription(text: "the build is ready"))
            let apple = TextTransformers.all().first { $0.kind == .foundationModels }
            guard await apple?.availability(for: sample).isAvailable == true else {
                throw ValidationError("Apple's on-device model is not available on this Mac.")
            }
            return router
        default:
            guard let model = LocalModel.named(engine) else {
                throw ValidationError("No such engine: \(engine)")
            }
            let cleanup = MLXCandidateScorer(model: model)
            try await cleanup.prepare()
            configuration.transformerPreference = [.localModel, .rules]
            return TextTransformers.router(configuration: configuration, localModel: cleanup)
        }
    }
}
