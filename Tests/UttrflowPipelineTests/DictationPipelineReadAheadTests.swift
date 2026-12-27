// Tests the reading of a window still being spoken: what it saves, and that the release alone decides the words.
import Foundation
import Synchronization
import Testing

@testable import UttrflowAI
@testable import UttrflowCore
@testable import UttrflowPipeline
import UttrflowTestSupport

/// A recogniser that hears one sentence for every two seconds of audio, so a longer reading begins with the shorter one.
private actor GrowingEngine: SpeechEngine {
    static let sentences = ["amber", "birch", "cedar", "dune", "elm", "fern", "grove"].map {
        "The \($0) worker reads the queue and then it writes the result to the store."
    }
    let kind = SpeechEngineKind.whisperKit
    private(set) var heard: [Duration] = []
    private let heldCall: Int?
    private let swap: @Sendable (_ call: Int, _ text: String) -> String
    private let score: @Sendable (_ call: Int) -> Double
    private var gate: CheckedContinuation<Void, Never>?

    init(
        holding heldCall: Int? = nil, score: @escaping @Sendable (Int) -> Double = { _ in 1 },
        swap: @escaping @Sendable (Int, String) -> String = { $1 }
    ) {
        self.heldCall = heldCall
        self.score = score
        self.swap = swap
    }

    var isHolding: Bool { gate != nil }

    func letGo() {
        gate?.resume()
        gate = nil
    }

    func prepare() async throws(SpeechEngineError) {}

    func transcribe(
        _ audio: AudioSamples, options: TranscriptionOptions
    ) async throws(SpeechEngineError) -> Transcription {
        heard.append(audio.duration)
        let call = heard.count
        if call == heldCall { await withCheckedContinuation { gate = $0 } }
        let count = max(1, Int(audio.duration.inSeconds / 2))
        let text = swap(call, Self.sentences.prefix(count).joined(separator: " "))
        let words = text.spokenWords.map(String.init)
        let each = audio.duration / words.count
        return Transcription(
            text: text,
            segments: [
                TranscriptionSegment(
                    text: text, start: .zero, end: audio.duration,
                    words: words.enumerated().map {
                        TranscribedWord(
                            text: $1, confidence: score(call), start: each * $0, end: each * ($0 + 1))
                    })
            ], audioDuration: audio.duration)
    }
}

/// The rules, remembering what they were asked.
private final class AskedRules: TranscriptCleaning, Sendable {
    private let asked = Mutex<[String]>([])

    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        asked.withLock { $0.append(request.transcription.text) }
        return try await RuleBasedTransformer().transform(request)
    }

    var texts: [String] { asked.withLock { $0 } }
}

/// One dictation of steady speech, some of it heard before the key comes up.
private struct Speaker {
    let capture: FakeAudioCaptureEngine
    let speech: GrowingEngine
    let cleaner = AskedRules()
    let pipeline: DictationPipeline

    init(saying seconds: Int, to speech: GrowingEngine = GrowingEngine()) {
        capture = FakeAudioCaptureEngine(stopOutcome: .success(Self.audio(seconds)))
        self.speech = speech
        pipeline = DictationPipeline(
            capture: capture, speech: speech, cleaner: cleaner,
            context: FakeContextEngine(context: .fixture()), inserter: FakeTextInserter(),
            clock: ManualClock())
    }

    static func audio(_ seconds: Int) -> AudioSamples {
        .canonical((0..<seconds * AudioSamples.canonicalSampleRate).map { 0.3 * Float(sin(Double($0) * 0.07)) })
    }

    /// Holds the key with `seconds` said until everything that can be done early has been.
    func hold(having seconds: Int) async throws {
        await capture.setCaptured(Self.audio(seconds))
        await pipeline.startRecording()
        try await eventually { await pipeline.heldWork.pause != nil }
        for asked in await pipeline.heldWork.answers { _ = await asked.answer.value }
    }

    func text() async -> String? {
        if case .inserted(let outcome) = await pipeline.currentState { outcome.text } else { nil }
    }

    /// What `seconds` of speech ends in when nothing is read ahead.
    static func afterRelease(_ seconds: Int) async -> String? {
        let speaker = Speaker(saying: seconds)
        await speaker.pipeline.startRecording()
        await speaker.pipeline.finishRecording()
        return await speaker.text()
    }
}

@Suite("Dictation pipeline: reading ahead while the key is held", .timeLimit(.minutes(1)))
struct DictationPipelineReadAheadTests {
    @Test("sentences finished before the release are tidied once, and the words are the release's own")
    func finishedSentencesAreTidiedOnce() async throws {
        let speaker = Speaker(saying: 14)
        try await speaker.hold(having: 10)
        let early = speaker.cleaner.texts
        #expect(early.count == 2)
        #expect(await speaker.text() == nil)

        await speaker.pipeline.finishRecording()

        #expect(await speaker.speech.heard == [.seconds(10), .seconds(14)], "the release reads it all again")
        let all = speaker.cleaner.texts
        #expect(Set(all).count == all.count, "no part is tidied twice")
        #expect(all.count > early.count)
        #expect(await speaker.text() == Speaker.afterRelease(14))
    }

    @Test("a sentence the release hears another way is tidied again")
    func changedSentenceIsTidiedAgain() async throws {
        let misheard = GrowingEngine { call, text in
            call == 1 ? text.replacingOccurrences(of: "amber", with: "ember") : text
        }
        let speaker = Speaker(saying: 14, to: misheard)
        try await speaker.hold(having: 10)
        #expect(speaker.cleaner.texts.contains { $0.contains("ember") })

        await speaker.pipeline.finishRecording()

        #expect(await speaker.text() == Speaker.afterRelease(14))
    }

    @Test("a dictation too short to have finished a part is not read ahead")
    func shortDictationIsReadOnce() async throws {
        let speaker = Speaker(saying: 6)
        try await speaker.hold(having: 6)
        #expect(await speaker.speech.heard.isEmpty)
        await speaker.pipeline.finishRecording()
        #expect(await speaker.speech.heard == [.seconds(6)])
    }

    @Test("a reading under way when the key comes up is not waited for")
    func readingIsLeftAtRelease() async throws {
        let speaker = Speaker(saying: 14, to: GrowingEngine(holding: 1))
        await speaker.capture.setCaptured(Speaker.audio(10))
        await speaker.pipeline.startRecording()
        try await eventually { await speaker.speech.isHolding }

        await speaker.pipeline.finishRecording()

        #expect(await speaker.speech.isHolding, "the words are in while the early reading still runs")
        #expect(await speaker.text() == Speaker.afterRelease(14))
        await speaker.speech.letGo()
    }

    @Test("a cancel stops the reading and leaves nothing tidied")
    func cancelLeavesNothing() async throws {
        let speaker = Speaker(saying: 14)
        try await speaker.hold(having: 10)
        await speaker.pipeline.cancel()
        #expect(await speaker.pipeline.heldWork.answers.isEmpty)
        #expect(await speaker.pipeline.heldWork.reading == nil)
    }
}
