// Tests that a dictation is tidied by the local model with AI suggestions off, and that pressure takes its memory back.

import Synchronization
import Testing
import UttrflowAI
import UttrflowCore
import UttrflowLocalModel
import UttrflowPipeline
import UttrflowPredict
import UttrflowTestSupport

@testable import Uttrflow

/// An installed model that loads from disk and writes the sentence with its marks.
private actor InstalledModel: ReleasableModel, CleanupModel {
    private(set) var downloads = 0
    private var isLoaded = false

    func prepare(onProgress: @escaping @Sendable (Double) -> Void) async throws { downloads += 1 }
    func reload() async throws { isLoaded = true }
    func release() async { isLoaded = false }
    var isReady: Bool { isLoaded }

    func forgetPrefixIndex() {}
    func forgetEverything() async {}
    func completions(for typed: String, in situation: GenerationSituation) async throws -> [String] { [] }
    func logLikelihood(of candidate: String, following context: String) async -> Double? { nil }
    func confidence(ofGenerated line: String) async -> Double? { nil }

    func availability(for language: LanguageCode?) async -> TransformerAvailability {
        isLoaded ? .available : .unavailable(reason: .other("the local model is not loaded"))
    }

    func rewrite(
        _ text: String, instructions: String, kind: TransformerKind
    ) async throws(TransformationError) -> String {
        "We should move the review to Thursday, because the large room is booked."
    }
}

/// What the app asked of the tidier's memory, in order.
private final class MemoryAsks: Sendable {
    private let asks = Mutex<[String]>([])
    var all: [String] { asks.withLock { $0 } }
    func record(_ ask: String) { asks.withLock { $0.append(ask) } }
}

@MainActor
@Suite("The local model tidies dictation with AI suggestions off", .timeLimit(.minutes(1)))
struct LocalTidierDictationTests {
    @Test("an installed model tidies a dictation nobody turned suggestions on for, and downloads nothing")
    func tidiesWithSuggestionsOff() async throws {
        let model = InstalledModel()
        let tidier = DictationTidyModel(
            localTidier: IdleReleasingModel(model: model, idleAfter: .seconds(600)),
            physicalMemory: 16 * 1_073_741_824, isInstalled: { true })
        let inserter = FakeTextInserter()
        let heard = "we should move the review to thursday because the large room is booked"
        let pipeline = DictationPipeline(
            capture: FakeAudioCaptureEngine(),
            speech: FakeSpeechEngine(transcribeOutcome: .success(.fixture(text: heard))),
            cleaner: TextTransformers.router(localModel: tidier),
            context: FakeContextEngine(context: .fixture()), inserter: inserter,
            metrics: RecordingMetricsRecorder(), clock: ContinuousClock())

        await pipeline.startRecording()
        try await eventually { await model.isReady }
        await pipeline.finishRecording()

        guard case .inserted(let outcome) = await pipeline.currentState else {
            Issue.record("the dictation did not finish")
            return
        }
        #expect(outcome.cleanedBy == .localModel)
        #expect(outcome.text.contains("Thursday, because"))
        #expect(await model.downloads == 0)
    }

    @Test("pressure sets the tidier aside with suggestions off, and calm lets it load again")
    func pressureReachesTheTidier() async throws {
        let asks = MemoryAsks()
        let sandbox = Sandbox()
        let app = AppDelegate(
            container: sandbox.root, clipboardSource: InMemoryClipboardSource(),
            localTidierMemory: LocalTidierMemory(
                status: InstalledModel(), setAside: { asks.record("set aside") },
                allowLoading: { asks.record("allow") }),
            waitForCalm: { _ in })
        app.memoryPressureChanged(to: .normal)
        app.memoryPressureChanged(to: .warning)
        try await eventually { asks.all == ["set aside"] }
        app.memoryPressureChanged(to: .normal)
        try await eventually { asks.all == ["set aside", "allow"] }
    }
}
