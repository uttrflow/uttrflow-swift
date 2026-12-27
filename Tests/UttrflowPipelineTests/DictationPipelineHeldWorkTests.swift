// Tests what is recognised and tidied while the key is held, against the same recording worked on after release.
import Foundation
import Synchronization
import Testing

@testable import UttrflowAI
@testable import UttrflowCore
@testable import UttrflowPipeline
import UttrflowTestSupport

/// Everything the recogniser was given for one window.
private struct Heard: Equatable {
    let samples: [Float]
    let options: TranscriptionOptions
}

/// A recogniser whose words depend only on the audio and the lead-in, so a different window or context reads differently.
private actor AudioReadingEngine: SpeechEngine {
    let kind = SpeechEngineKind.whisperKit
    private(set) var windows: [Heard] = []
    private let failingCalls: Set<Int>
    private var heldCall: Int?
    private var gate: CheckedContinuation<Void, Never>?

    init(failingCalls: Set<Int> = [], holding heldCall: Int? = nil) {
        self.failingCalls = failingCalls
        self.heldCall = heldCall
    }

    var isHolding: Bool { gate != nil }

    func release() {
        gate?.resume()
        gate = nil
    }

    func prepare() async throws(SpeechEngineError) {}

    func transcribe(
        _ audio: AudioSamples, options: TranscriptionOptions
    ) async throws(SpeechEngineError) -> Transcription {
        windows.append(Heard(samples: audio.samples, options: options))
        let call = windows.count
        if call == heldCall { await withCheckedContinuation { gate = $0 } }
        if failingCalls.contains(call) { throw .transcriptionFailed(description: "call \(call)") }
        let names = ["amber", "birch", "cedar", "dune", "elm", "fern", "grove"]
        let pick = (audio.samples.count / 320 + (options.precedingText?.count ?? 0)) % names.count
        let sentence = "The \(names[pick]) worker reads the queue and writes the result to the store."
        let text = Array(repeating: sentence, count: 3).joined(separator: " ")
        let spoken = text.spokenWords
        let each = audio.duration / spoken.count
        return Transcription(
            text: text, detectedLanguage: DetectedLanguage(code: .english, confidence: 1),
            segments: [
                TranscriptionSegment(
                    text: text, start: .zero, end: audio.duration,
                    words: spoken.enumerated().map {
                        TranscribedWord(
                            text: String($1), confidence: 1, start: each * $0, end: each * ($0 + 1))
                    })
            ], audioDuration: audio.duration)
    }
}

/// The rules, remembering every request they were given.
private final class CountingCleaner: TranscriptCleaning, Sendable {
    private let asked = Mutex<[TransformationRequest]>([])

    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        asked.withLock { $0.append(request) }
        return try await RuleBasedTransformer().transform(request)
    }

    var requests: [TransformationRequest] { asked.withLock { $0 } }
}

/// A cleaner that runs a step of the test before it answers.
private actor StoppingCleaner: TranscriptCleaning {
    private var step: @Sendable () async -> Void = {}
    private(set) var asked = 0

    func beforeAnswering(_ step: @escaping @Sendable () async -> Void) { self.step = step }

    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        asked += 1
        await step()
        return TransformationResult(text: request.transcription.text, producedBy: .rules)
    }
}

/// A cleaner that keeps its first answer back until it is let go.
private actor HoldingCleaner: TranscriptCleaning {
    private var gate: CheckedContinuation<Void, Never>?
    private(set) var asked = 0

    var isHolding: Bool { gate != nil }

    func letGo() {
        gate?.resume()
        gate = nil
    }

    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        asked += 1
        if asked == 1 { await withCheckedContinuation { gate = $0 } }
        return TransformationResult(text: request.transcription.text, producedBy: .rules)
    }
}

/// A model that finishes one part, marked by a word in capitals, and then never answers again.
private actor HangingModel: TextTransformationEngine {
    static let mark = "QUEUE"
    let kind = TransformerKind.foundationModels
    private var hasAnswered = false
    private(set) var isHanging = false

    func availability(for request: TransformationRequest) async -> TransformerAvailability { .available }

    func transform(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> TransformationResult {
        guard hasAnswered else {
            hasAnswered = true
            let tidied = try await RuleBasedTransformer().transform(request).text
            return TransformationResult(
                text: tidied.replacingOccurrences(of: "queue", with: Self.mark), producedBy: kind)
        }
        isHanging = true
        while !Task.isCancelled { await Task.yield() }
        throw .cancelled
    }
}

/// A model that fails its first request and answers every one after it.
private actor FailingOnceModel: TextTransformationEngine {
    let kind = TransformerKind.foundationModels
    private var hasFailed = false

    func availability(for request: TransformationRequest) async -> TransformerAvailability { .available }

    func transform(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> TransformationResult {
        guard hasFailed else {
            hasFailed = true
            throw .noCapableTransformer
        }
        return TransformationResult(text: request.transcription.text, producedBy: kind)
    }
}

/// How many outcomes the engines were reported to have.
private final class OutcomeCount: TidyOutcomeRecording, Sendable {
    private let told = Mutex(0)
    func record(_ outcome: TidyOutcome) async { told.withLock { $0 += 1 } }
    var count: Int { told.withLock { $0 } }
}

/// One dictation of a recording the microphone had delivered, in part or whole, before the key came up.
private struct Rig {
    static let windowing = SpeechWindowing(comfortableLength: 1, maximumLength: 2.2, minimumSpeech: 0.2)

    let capture: FakeAudioCaptureEngine
    let speech: AudioReadingEngine
    let cleaner = CountingCleaner()
    let inserter = FakeTextInserter()
    let pipeline: DictationPipeline

    init(
        _ recording: AudioSamples, speech: AudioReadingEngine = AudioReadingEngine(),
        cleaner tidier: (any TranscriptCleaning)? = nil, clock: ManualClock = ManualClock()
    ) {
        capture = FakeAudioCaptureEngine(stopOutcome: .success(recording))
        self.speech = speech
        pipeline = DictationPipeline(
            capture: capture, speech: speech, cleaner: tidier ?? cleaner,
            context: FakeContextEngine(context: .fixture()), inserter: inserter, clock: clock,
            windowing: Self.windowing)
    }

    /// Phrases with pauses between them, each long enough to settle the window before it.
    static func recording(phrases: Int) -> [Float] {
        let rate = Double(AudioSamples.canonicalSampleRate)
        var samples: [Float] = []
        for phrase in 0..<phrases {
            let length = Int((1.1 + 0.1 * Double(phrase % 4)) * rate)
            samples += (0..<length).map { (index: Int) -> Float in 0.3 * Float(sin(Double(index) * 0.07)) }
            samples += [Float](repeating: 0, count: Int(0.4 * rate))
        }
        return samples
    }

    /// Holds the key until everything that can be worked on early has been.
    func hold(hearing audio: AudioSamples) async throws {
        await capture.setCaptured(audio)
        await pipeline.startRecording()
        try await eventually { await pipeline.heldWork.pause != nil }
        for asked in await pipeline.heldWork.answers { _ = await asked.answer.value }
    }

    func text() async -> String? {
        if case .inserted(let outcome) = await pipeline.currentState { outcome.text } else { nil }
    }

    /// The words the same recording ends in when nothing is worked on before release.
    static func afterRelease(_ recording: AudioSamples) async -> (text: String?, windows: [Heard]) {
        let rig = Rig(recording)
        await rig.pipeline.startRecording()
        await rig.pipeline.finishRecording()
        return (await rig.text(), await rig.speech.windows)
    }
}

@Suite("Dictation pipeline: what is finished while the key is held", .timeLimit(.minutes(1)))
struct DictationPipelineHeldWorkTests {
    @Test("the words and windows are those of the same recording after release", arguments: [2, 5, 9, 14])
    func sameWordsAsAfterRelease(phrases: Int) async throws {
        let recording = AudioSamples.canonical(Rig.recording(phrases: phrases))
        let expected = await Rig.afterRelease(recording)
        let rig = Rig(recording)
        try await rig.hold(hearing: recording)
        let early = await rig.speech.windows.count
        #expect(rig.inserter.received.isEmpty)
        #expect(await rig.pipeline.currentState == .recording)

        await rig.pipeline.finishRecording()

        #expect(expected.text != nil)
        #expect(await rig.text() == expected.text)
        #expect(await rig.speech.windows == expected.windows)
        #expect(expected.windows.count - early <= 2, "only the end of the recording waits for the release")
    }

    @Test("a finished part is tidied while the key is held, and not again after it")
    func finishedPartsAreTidiedOnce() async throws {
        let recording = AudioSamples.canonical(Rig.recording(phrases: 14))
        let rig = Rig(recording)
        try await rig.hold(hearing: recording)
        let early = rig.cleaner.requests
        #expect(early.count >= 3)

        await rig.pipeline.finishRecording()

        let all = rig.cleaner.requests
        #expect(all.count - early.count <= 2, "only the end of the text waits for the release")
        #expect(all.indices.allSatisfy { !all[..<$0].contains(all[$0]) }, "no part is tidied twice")
        #expect(await rig.pipeline.heldWork.answers.isEmpty)
    }

    @Test("a cancelled dictation drops the words worked out while it was held")
    func cancelLeavesNothing() async throws {
        let recording = AudioSamples.canonical(Rig.recording(phrases: 9))
        let rig = Rig(recording)
        try await rig.hold(hearing: recording)
        let read = await rig.speech.windows.count

        await rig.pipeline.cancel()

        #expect(await rig.pipeline.heldWork.recognising == nil)
        #expect(await rig.pipeline.heldWork.answers.isEmpty)
        #expect(rig.inserter.received.isEmpty)
        #expect(await rig.speech.windows.count == read)

        // The next dictation starts from its own first window.
        let expected = await Rig.afterRelease(recording)
        try await rig.hold(hearing: recording)
        await rig.pipeline.finishRecording()
        #expect(await rig.text() == expected.text)
    }

    @Test("cancelling while a part is tidied asks for no part after it")
    func cancelStopsTheParts() async throws {
        let words = Array(repeating: "we moved the pump and then we cleaned the filter.", count: 40)
        let recording = AudioSamples.canonical(Rig.recording(phrases: 1))
        let cleaner = StoppingCleaner()
        let pipeline = DictationPipeline(
            capture: FakeAudioCaptureEngine(stopOutcome: .success(recording)),
            speech: FakeSpeechEngine(
                transcribeOutcome: .success(Transcription(text: words.joined(separator: " ")))),
            cleaner: cleaner, context: FakeContextEngine(context: .fixture()), inserter: FakeTextInserter(),
            clock: ManualClock())
        await cleaner.beforeAnswering { await pipeline.cancel() }

        await pipeline.startRecording()
        await pipeline.finishRecording()

        #expect(await cleaner.asked == 1)
    }

    @Test("a window that failed while the key was held is recognised again after release")
    func heldFailureIsTriedAgain() async throws {
        let recording = AudioSamples.canonical(Rig.recording(phrases: 5))
        let expected = await Rig.afterRelease(recording)
        let rig = Rig(recording, speech: AudioReadingEngine(failingCalls: [2]))
        await rig.capture.setCaptured(recording)
        await rig.pipeline.startRecording()
        try await eventually { await rig.speech.windows.count == 2 }
        _ = await rig.pipeline.heldWork.recognising?.value

        await rig.pipeline.finishRecording()

        #expect(await rig.text() == expected.text)
        #expect(await rig.speech.windows.count == expected.windows.count + 1)
    }

    @Test(
        "a decode the key comes up on is waited for, and its failure is not waited for twice",
        arguments: [false, true])
    func decodeUnderWayAtRelease(fails: Bool) async throws {
        let recording = AudioSamples.canonical(Rig.recording(phrases: 5))
        let expected = await Rig.afterRelease(recording)
        let rig = Rig(recording, speech: AudioReadingEngine(failingCalls: fails ? [1] : [], holding: 1))
        await rig.capture.setCaptured(recording)
        await rig.pipeline.startRecording()
        try await eventually { await rig.speech.isHolding }

        let finishing = await rig.pipeline.stopListening()
        await rig.speech.release()
        await finishing?.value

        #expect(await rig.text() == (fails ? nil : expected.text))
        #expect(await rig.speech.windows == (fails ? Array(expected.windows.prefix(1)) : expected.windows))
    }

    /// Every word of the end the model never tidied is still written, beside the parts it finished in time.
    @Test("a model still writing at the target is left, and no spoken word is lost")
    func slowModelLosesNoWords() async throws {
        let clock = ManualClock()
        let model = HangingModel()
        let recording = AudioSamples.canonical(Rig.recording(phrases: 9))
        let rig = Rig(
            recording,
            cleaner: TransformerRouter(
                engines: [model, RuleBasedTransformer()], preference: [.foundationModels, .rules],
                clock: clock), clock: clock)
        await rig.capture.setCaptured(recording)
        await rig.pipeline.startRecording()
        try await eventually { await model.isHanging }

        let finishing = Task { await rig.pipeline.finishRecording() }
        try await eventually { await rig.pipeline.currentState == .tidying }
        while await rig.text() == nil {
            try Task.checkCancellation()
            clock.advanceIfSomethingIsWaiting(exactly: StageTimeout.modelsAfterRelease)
            await Task.yield()
        }
        await finishing.value

        let expected = await Rig.afterRelease(recording)
        let text = try #require(await rig.text())
        #expect(text.contains(HangingModel.mark), "the part the model finished is kept")
        #expect(text.contains("queue"), "the parts it did not finish are the rules' own")
        #expect(text.replacingOccurrences(of: HangingModel.mark, with: "queue") == expected.text)
        #expect(clock.now.offset <= .seconds(3))
    }

    @Test("a dictation that fails after release leaves nothing being tidied")
    func failureDropsTheParts() async throws {
        let recording = AudioSamples.canonical(Rig.recording(phrases: 14))
        let windows = await Rig.afterRelease(recording).windows.count
        let rig = Rig(recording, speech: AudioReadingEngine(failingCalls: [windows]))
        try await rig.hold(hearing: recording)
        #expect(await !rig.pipeline.heldWork.answers.isEmpty)

        await rig.pipeline.finishRecording()

        #expect(await rig.text() == nil)
        #expect(await rig.pipeline.heldWork.answers.isEmpty)
    }

    @Test("a part that failed while the key was held is reported once, by the attempt that is used")
    func failedPartIsReportedOnce() async throws {
        let recording = AudioSamples.canonical(Rig.recording(phrases: 9))
        let told = OutcomeCount()
        let rig = Rig(
            recording,
            cleaner: TransformerRouter(
                engines: [FailingOnceModel()], preference: [.foundationModels], clock: ManualClock(),
                outcomes: told))
        try await rig.hold(hearing: recording)
        let parts = TextParts.ranges(of: (await Rig.afterRelease(recording).text ?? "").spokenWords.map(String.init))
        #expect(told.count == 0)

        await rig.pipeline.finishRecording()

        #expect(await rig.text() != nil)
        #expect(told.count == parts.count)
    }

    @Test("a cancel while a held part is waited for asks the tidier for nothing more")
    func cancelWhileWaitingForAHeldPart() async throws {
        let recording = AudioSamples.canonical(Rig.recording(phrases: 5))
        let cleaner = HoldingCleaner()
        let rig = Rig(recording, cleaner: cleaner)
        await rig.capture.setCaptured(recording)
        await rig.pipeline.startRecording()
        try await eventually { await cleaner.isHolding }

        let finishing = Task { await rig.pipeline.finishRecording() }
        try await eventually { await rig.pipeline.currentState == .tidying }
        await rig.pipeline.cancel()
        await cleaner.letGo()
        await finishing.value

        #expect(await cleaner.asked == 1)
        #expect(rig.inserter.received.isEmpty)
    }

    /// The microphone change reaches the pipeline only with the finished recording.
    @Test("windows the finished recording is not cut into are recognised again")
    func movedCutsStartAgain() async throws {
        let samples = Rig.recording(phrases: 9)
        let change = AudioSamples.canonicalSampleRate / 2
        let recording = AudioSamples.canonical(samples, discontinuities: [change])
        let expected = await Rig.afterRelease(recording)
        let rig = Rig(recording)
        try await rig.hold(hearing: .canonical(samples))

        await rig.pipeline.finishRecording()

        #expect(await rig.text() == expected.text)
        #expect(await rig.speech.windows.suffix(expected.windows.count).elementsEqual(expected.windows))
    }

    @Test("a microphone change while the key is held keeps the windows of the finished recording")
    func microphoneChange() async throws {
        let samples = Rig.recording(phrases: 9)
        let recording = AudioSamples.canonical(
            samples, discontinuities: [AudioSamples.canonicalSampleRate * 4])
        let expected = await Rig.afterRelease(recording)
        let rig = Rig(recording)
        try await rig.hold(hearing: recording)

        await rig.pipeline.finishRecording()

        #expect(await rig.text() == expected.text)
        #expect(await rig.speech.windows == expected.windows)
    }
}
