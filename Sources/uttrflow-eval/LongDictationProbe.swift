// The `long-dictation` command: the five measures of long dictations, on the text the app would insert.
import ArgumentParser
private import Foundation
private import UttrflowAI
private import UttrflowAudio
private import UttrflowCore
private import UttrflowEval
private import UttrflowSpeech

/// Scores a folder of recordings through the whole pipeline or, given no folder, the written transcripts alone.
struct LongDictationProbe: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "long-dictation",
        abstract:
            "Score long dictations on the final text: words, terms, foreign words, stops and sentences.",
        discussion: """
            With --corpus-path, every English recording in the folder is dictated through the whole pipeline, \
            and real voices are reported apart from synthetic ones. Without it, the long dictations are scored \
            from the transcripts written in the corpus, which needs no audio and no speech model.
            """
    )

    /// The clean-up engines a run can be scored under.
    enum Cleaner: String, ExpressibleByArgument, CaseIterable {
        case shipping, rules
    }

    @Option(name: .long, help: "A folder of recordings made by `record`; it is only read.")
    var corpusPath: String?

    @Option(name: .long, help: "Clean up as the app does (shipping) or with the rules alone (rules).")
    var cleaner = Cleaner.shipping

    @Flag(
        name: .long,
        help: "Hand each recording over at once instead of at speaking pace; pieces may be cut elsewhere.")
    var fast = false

    @Option(name: .customLong("model"), help: "Speech model variant. Defaults to the shipping model.")
    var modelVariant: String?

    @Option(name: .long, help: "Load the speech model from this folder instead of the model store.")
    var modelFolder: String?

    @Option(name: .long, help: "A stored run: compared with, or written by --save-baseline.")
    var baseline: String?

    @Flag(name: .long, help: "Write this run to --baseline instead of comparing with it.")
    var saveBaseline = false

    @Flag(
        name: .long, help: "Exit non-zero when any measure is worse than --baseline, or cannot be compared.")
    var failOnRegression = false

    @Flag(name: .long, help: "Also print each dictation's faults and final text.")
    var list = false

    func validate() throws {
        if baseline == nil, saveBaseline || failOnRegression {
            throw ValidationError("--save-baseline and --fail-on-regression need --baseline <file>.")
        }
    }

    func run() async throws {
        let cleaning: any TranscriptCleaning =
            switch cleaner {
            case .shipping: TextTransformers.router()
            case .rules:
                TextTransformers.router(
                    configuration: EngineConfiguration(speech: .whisperKit, transformerPreference: [.rules]))
            }
        let scorer = LongDictationScorer(cleaner: cleaning) { WordForms.sameForm($0, $1) }
        let scored: [ScoredDictation]
        var context: [MishearingVerdict] = []
        if let corpusPath {
            scored = try await score(folder: corpusPath, by: scorer, cleaning: cleaning)
            print(LongDictationReport.recordings(scored))
        } else {
            scored = await scorer.scoreTexts()
            context = await scorer.judgeContext()
            print(LongDictationReport.texts(scored, context: context))
        }
        if list { print("\n" + LongDictationReport.details(scored)) }
        try judge(LongDictationRun(cleaner: cleaner.rawValue, scored: scored, context: context))
    }

    /// Dictates every scorable recording in the folder, naming each one left out.
    private func score(
        folder: String, by scorer: LongDictationScorer, cleaning: any TranscriptCleaning
    ) async throws -> [ScoredDictation] {
        let store = TranscriptionCorpusStore(directory: URL(fileURLWithPath: folder))
        let recorded = try store.all(ordering: PassageSet.long.passages)
        guard !recorded.isEmpty else {
            throw CleanExit.message(
                "\(folder) holds no recordings. Make them with: uttrflow-eval record --passages long")
        }
        let speech = try await preparedSpeech()
        let replay = DictationReplay(speech: speech, cleaner: cleaning, pace: fast ? .atOnce : .spoken)
        var scored: [ScoredDictation] = []
        for recording in recorded {
            if let reason = LongDictationScorer.refusal(of: recording.passage) {
                print("Left out \(recording.id): \(reason).")
                continue
            }
            Terminal.show("Dictating \(recording.id), \(Int(recording.durationSeconds)) s…")
            let audio = try AudioFileReader.read(contentsOf: store.audioURL(for: recording.id))
            scored.append(await scorer.score(recording, audio: audio, by: replay))
            Terminal.clearLine()
        }
        return scored
    }

    private func preparedSpeech() async throws -> any SpeechEngine {
        guard let model = modelVariant.map(SpeechModel.named) ?? .default else {
            throw ValidationError("Unknown model '\(modelVariant ?? "")'.")
        }
        let store = FileSystemSpeechModelStore.whisperKit()
        guard modelFolder != nil || store.isInstalled(model) else {
            throw CleanExit.message("\(model.variant) is not installed. Run: uttrflow-dev models install")
        }
        let speech = SpeechEngineFactory.make(
            kind: .whisperKit, model: model,
            modelFolder: modelFolder.map { URL(fileURLWithPath: $0) } ?? store.location(of: model))
        try await speech.prepare()
        return speech
    }

    /// Writes the run as the baseline, or names every measure that is worse than it.
    private func judge(_ run: LongDictationRun) throws {
        guard let baseline else { return }
        let url = URL(fileURLWithPath: baseline)
        if saveBaseline {
            try run.write(to: url)
            print("\nBaseline written to \(baseline).")
            return
        }
        let stored = try LongDictationRun.read(from: url)
        if let reason = run.mismatch(with: stored) {
            print("\nNo verdict against \(baseline): \(reason). Record it again with --save-baseline.")
            if failOnRegression { throw ExitCode.failure }
            return
        }
        let worse = run.regressions(from: stored)
        guard !worse.isEmpty else {
            print("\nNo measure is worse than \(baseline).")
            return
        }
        print("\nWorse than \(baseline):")
        for line in worse { print("  \(line)") }
        if failOnRegression { throw ExitCode.failure }
    }
}

extension PassageSet: ExpressibleByArgument {}
