// Tests that a file played as a microphone hands over what a microphone would, when it would.
import Testing
import UttrflowAudio
import UttrflowCore

@testable import UttrflowEval

@Suite("Playback microphone")
struct PlaybackCaptureEngineTests {
    private let audio = AudioSamples.canonical([Float](repeating: 0.1, count: 4_000))

    @Test("at once, the whole file is there at key-down, and a second start is refused")
    func atOnce() async throws {
        let engine = PlaybackCaptureEngine(audio: audio, sharesEarly: true, realTime: false)
        #expect(await engine.capturedSoFar().isEmpty)
        try await engine.start()
        #expect(await engine.state == .recording)
        await #expect(throws: AudioCaptureError.alreadyRecording) { try await engine.start() }
        #expect(await engine.capturedSoFar().samples.count == 4_000)
        #expect(await engine.capturedSoFar(from: 3_000).samples.count == 1_000)
        #expect(try await engine.stop().samples.count == 4_000)
        await #expect(throws: AudioCaptureError.notRecording) { try await engine.stop() }
    }

    @Test("at speaking pace, the file is whole once it has played out")
    func spoken() async throws {
        let engine = PlaybackCaptureEngine(audio: audio, sharesEarly: false)
        try await engine.start()
        await engine.playedOut()
        #expect(await engine.capturedSoFar().isEmpty)
        #expect(await engine.capturedSoFar(from: 0).isEmpty)
        #expect(try await engine.stop().samples.count == 4_000)
    }

    @Test("a cancelled recording leaves nothing and can start again")
    func cancelled() async throws {
        let engine = PlaybackCaptureEngine(audio: audio, sharesEarly: true, realTime: false)
        try await engine.start()
        await engine.cancel()
        #expect(await engine.state == .idle)
        try await engine.start()
        #expect(try await engine.stop().samples.count == 4_000)
    }

    @Test("the screen shows what it is given and the field takes the words")
    func screenAndField() async throws {
        #expect(await FixedScreen().currentContext() == AppContext())
        _ = try await UnseenInserter().insert("words")
    }
}
