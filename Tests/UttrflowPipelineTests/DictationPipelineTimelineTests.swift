// Pins stage overlap after release on a virtual clock, with scripted recognition and tidy durations.
import Foundation
import Synchronization
import Testing

@testable import UttrflowCore
@testable import UttrflowPipeline
@testable import UttrflowTestSupport

// MARK: - Virtual timeline

/// One stage call as it ran on the virtual clock, numbered in the order its kind was called.
private struct StageRun: Sendable, Equatable {
    let name: String
    let start: Duration
    var end: Duration?
}

/// Every stage call the fakes made, so a test can read what ran beside what.
private final class Timeline: Sendable {
    private let runs = Mutex<[StageRun]>([])

    /// Records a stage starting now, named by its kind and how many of that kind came before it.
    func begin(_ kind: String, at now: Duration) -> Int {
        runs.withLock { runs in
            let ordinal = runs.filter { $0.name.hasPrefix(kind + " ") }.count + 1
            runs.append(StageRun(name: "\(kind) \(ordinal)", start: now))
            return runs.count - 1
        }
    }

    func end(_ index: Int, at now: Duration) {
        runs.withLock { $0[index].end = now }
    }

    /// The stages started and not yet finished, in the order they started.
    var running: Set<String> { runs.withLock { Set($0.filter { $0.end == nil }.map(\.name)) } }

    func run(_ name: String) -> StageRun? { runs.withLock { $0.first { $0.name == name } } }
}

/// A view of the shared virtual clock that logs each sleep as one call of a named stage.
private struct StageClock: Clock {
    typealias Instant = ManualClock.Instant

    let base: ManualClock
    let kind: String
    let timeline: Timeline

    var now: Instant { base.now }
    var minimumResolution: Duration { base.minimumResolution }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let index = timeline.begin(kind, at: base.now.offset)
        do {
            try await base.sleep(until: deadline, tolerance: tolerance)
        } catch {
            timeline.end(index, at: base.now.offset)
            throw error
        }
        // The deadline, not the reading after waking, since the test may advance again before this resumes.
        timeline.end(index, at: deadline.offset)
    }
}

/// Recordings whose pauses fall where the windowing below cuts.
private enum Take {
    static let rate = AudioSamples.canonicalSampleRate

    static func tone(_ seconds: Double) -> [Float] {
        (0..<Int(seconds * Double(rate))).map { 0.3 * Float(sin(Double($0) * 0.07)) }
    }

    static func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * Double(rate)))
    }

    /// Three phrases with a clear pause after the first two.
    static let threePieces = AudioSamples.canonical(
        tone(1.2) + silence(0.5) + tone(1.2) + silence(0.5) + tone(0.4))
}

/// Windows short enough for a test recording to have several.
private let quick = SpeechWindowing(comfortableLength: 1, maximumLength: 2.2, minimumSpeech: 0.2)

private let recognition = Duration.milliseconds(300)
private let tidy = Duration.milliseconds(200)

/// A pipeline whose recogniser and tidier take scripted virtual time, and the clock and log that show it.
private struct Rig {
    let clock = ManualClock()
    let timeline = Timeline()
    let capture: FakeAudioCaptureEngine
    let speech: FakeSpeechEngine
    let cleaner: FakeTranscriptCleaner
    let pipeline: DictationPipeline

    init(
        audio: AudioSamples = Take.threePieces, windowing: SpeechWindowing = quick,
        heard: ScriptedSequence<Transcription, SpeechEngineError> = .successes(
            [.fixture(text: "one"), .fixture(text: "two"), .fixture(text: "three")]),
        recognitionDuration: Duration = recognition, tidyDuration: Duration = tidy
    ) {
        capture = FakeAudioCaptureEngine(stopOutcome: .success(audio))
        speech = FakeSpeechEngine(
            transcribing: heard,
            takes: .slept(
                recognitionDuration,
                on: StageClock(base: clock, kind: "recognise", timeline: timeline)))
        let cleaner = FakeTranscriptCleaner(
            takes: .slept(
                tidyDuration, on: StageClock(base: clock, kind: "tidy", timeline: timeline)))
        self.cleaner = cleaner
        pipeline = DictationPipeline(
            capture: capture, speech: speech, cleaner: cleaner,
            context: FakeContextEngine(context: .fixture()), inserter: FakeTextInserter(), clock: clock,
            windowing: windowing)
    }

    var now: Duration { clock.now.offset }

    /// Waits for exactly these stages to be running before the test moves the clock, however long a loaded run takes.
    func expectRunning(
        _ names: Set<String>, sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        do {
            try await eventually { timeline.running == names }
        } catch {
            // The time limit ended the wait: say which stages were running, then stop the test rather than move the clock out of step.
            #expect(timeline.running == names, sourceLocation: sourceLocation)
            throw error
        }
    }

    /// Moves the virtual clock, waking every stage due by then.
    func advance(by duration: Duration) {
        clock.advance(by: duration)
    }

    func start(_ name: String) -> Duration? { timeline.run(name)?.start }
}

// MARK: - Tests

@Suite("Dictation pipeline: stage overlap on a virtual clock", .timeLimit(.minutes(1)))
struct DictationPipelineTimelineTests {
    @Test("nothing runs while the key is held, then each recognition runs beside the last piece's tidy")
    func recognitionOverlapsTheTidyAfterRelease() async throws {
        let rig = Rig()
        await rig.capture.setCaptured(Take.threePieces)
        await rig.pipeline.startRecording()
        rig.advance(by: .seconds(5))
        try await rig.expectRunning([])

        let keyUp = rig.now
        let finishing = Task { await rig.pipeline.finishRecording() }
        try await rig.expectRunning(["recognise 1"])
        #expect(rig.start("recognise 1") == keyUp)
        rig.advance(by: recognition)
        for piece in 2...3 {
            try await rig.expectRunning(["tidy \(piece - 1)", "recognise \(piece)"])
            rig.advance(by: tidy)
            try await rig.expectRunning(["recognise \(piece)"])
            rig.advance(by: recognition - tidy)
        }
        try await rig.expectRunning(["tidy 3"])
        rig.advance(by: tidy)
        await finishing.value

        #expect(rig.now - keyUp == recognition * 3 + tidy, "only the last tidy adds to the recognitions")
        #expect(await rig.speech.transcribeCalls.events.count == 3)
    }

    @Test("ninety seconds with no pause is cut at thirty")
    func pauseFreeInputIsCutAtTheWindowLimit() async throws {
        let audio = AudioSamples.canonical(Take.tone(90))
        let rig = Rig(audio: audio, windowing: .standard, recognitionDuration: .zero, tidyDuration: .zero)
        await rig.pipeline.startRecording()
        await rig.pipeline.finishRecording()

        let counts = await rig.speech.transcribeCalls.events.map(\.audio.samples.count)
        #expect(counts.count >= 3)
        #expect(counts.allSatisfy { $0 <= 30 * Take.rate })
        #expect(counts.reduce(0, +) == audio.samples.count)
    }
}
