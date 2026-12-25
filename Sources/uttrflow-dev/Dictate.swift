import ArgumentParser
import Foundation
import UttrflowAI
import UttrflowAudio
import UttrflowCore
import UttrflowEval
import UttrflowPipeline
import UttrflowSpeech

/// Plays a recording into the real pipeline at real time and reports the wait after the key comes up.
struct Dictate: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Dictate an audio file through the whole pipeline, as if it were spoken live."
    )

    @Argument(help: "A 16 kHz mono WAV to play into the pipeline.")
    var file: String

    @Flag(name: .long, help: "Do all the work after the key comes up, the way it used to be done.")
    var allAtOnce = false

    @Option(name: .customLong("model"), help: "Model variant. Defaults to the shipping model.")
    var modelVariant: String?

    @Option(name: .shortAndLong, help: "Force one transformer: foundationModels or rules.")
    var engine: String?

    @OptionGroup var modelsDirectory: ModelsDirectoryOptionGroup

    func run() async throws {
        let model = try resolve(modelVariant)
        let store = try modelsDirectory.store()
        guard store.isInstalled(model) else {
            throw notInstalled(model, in: store)
        }
        let audio = try AudioFileReader.read(contentsOf: URL(fileURLWithPath: file))
        guard !audio.isEmpty else { throw CleanExit.message("The file holds no audio.") }

        var configuration = EngineConfiguration.default
        if let engine {
            guard let kind = TransformerKind(rawValue: engine), TransformerKind.selectable.contains(kind)
            else { throw ValidationError("Unknown transformer '\(engine)'.") }
            configuration.transformerPreference = [kind]
        }
        let speech = SpeechEngineFactory.make(
            kind: .whisperKit, model: model, modelFolder: store.location(of: model))
        let playback = PlaybackCaptureEngine(audio: audio, sharesEarly: !allAtOnce)
        let inserter = UnseenInserter()
        let pipeline = DictationPipeline(
            capture: playback, speech: speech, cleaner: TextTransformers.router(configuration: configuration),
            context: FixedScreen(), inserter: inserter,
            windowing: allAtOnce ? .onePiece : .standard)

        print("Loading the recogniser…")
        await pipeline.prepare()
        guard await pipeline.isReady else { throw CleanExit.message("The recogniser did not load.") }

        let states = await pipeline.states()
        let watcher = Task { () -> (DictationState, ContinuousClock.Instant) in
            for await state in states where !state.isBusy && state != .idle {
                return (state, ContinuousClock.now)
            }
            return (.idle, ContinuousClock.now)
        }

        let how = allAtOnce ? ", all work at key-up" : ""
        print("Playing \(seconds(audio.duration))s of audio as if spoken\(how)…")
        await pipeline.startRecording()
        await playback.playedOut()
        let keyUp = ContinuousClock.now
        await pipeline.finishRecording()
        let (ended, at) = await watcher.value
        let wait = keyUp.duration(to: at)

        switch ended {
        case .inserted(let outcome):
            print("\n\(outcome.text)\n")
            print("  audio        \(seconds(audio.duration))s")
            print("  wait         \(seconds(wait))s after the key came up")
            print("  tidied by    \(outcome.cleanedBy.rawValue)")
        case .failed(let failure):
            print("\nFailed: \(failure.message)")
            print("  wait         \(seconds(wait))s after the key came up")
        default:
            print("\nEnded in \(ended)")
        }
    }

    private func seconds(_ duration: Duration) -> String {
        String(format: "%.2f", duration.inSeconds)
    }
}

extension SpeechWindowing {
    /// Never cuts, so a recording is recognised and tidied whole at the end.
    fileprivate static let onePiece = SpeechWindowing(
        minimumLength: .infinity, sentencePause: .infinity, comfortableLength: .infinity,
        anyPause: .infinity, maximumLength: .infinity)
}
