// The stand-ins that let a file be dictated through the real pipeline: a microphone, a screen and a field.
import UttrflowAudio
package import UttrflowCore

/// A microphone that plays a file at real time, or hands it over at once, so working ahead has something to work on.
package actor PlaybackCaptureEngine: AudioCaptureEngine {
    private let audio: AudioSamples
    private let sharesEarly: Bool
    private let realTime: Bool
    private let accumulator = SampleAccumulator()
    private var currentState: AudioCaptureState = .idle
    private var feeder: Task<Void, Never>?

    package init(audio: AudioSamples, sharesEarly: Bool, realTime: Bool = true) {
        self.audio = audio
        self.sharesEarly = sharesEarly
        self.realTime = realTime
    }

    package var state: AudioCaptureState { currentState }

    package func start() async throws(AudioCaptureError) {
        guard currentState == .idle else { throw .alreadyRecording }
        accumulator.reset()
        currentState = .recording
        let block = audio.sampleRate / 10
        let samples = audio.samples
        let accumulator = self.accumulator
        // All at once is a key held for exactly as long as the file, with nothing left to do but the release.
        guard realTime else {
            accumulator.append(samples)
            return
        }
        feeder = Task {
            var cursor = 0
            let started = ContinuousClock.now
            while cursor < samples.count, !Task.isCancelled {
                let end = Swift.min(cursor + block, samples.count)
                accumulator.append(Array(samples[cursor..<end]))
                cursor = end
                let due = started + .milliseconds(100 * (cursor / block))
                try? await Task.sleep(until: due, clock: .continuous)
            }
        }
    }

    /// Returns once the whole file has been fed, which is when the key would come up.
    package func playedOut() async {
        await feeder?.value
    }

    package func stop() async throws(AudioCaptureError) -> AudioSamples {
        guard currentState == .recording else { throw .notRecording }
        feeder?.cancel()
        currentState = .idle
        return .canonical(accumulator.take())
    }

    package func cancel() async {
        feeder?.cancel()
        accumulator.reset()
        currentState = .idle
    }

    package func capturedSoFar() async -> AudioSamples {
        guard sharesEarly, currentState == .recording else { return .empty }
        return .canonical(accumulator.snapshot)
    }

    package func capturedSoFar(from start: Int) async -> AudioSamples {
        guard sharesEarly, currentState == .recording else { return .empty }
        return .canonical(accumulator.samples(from: start))
    }
}

/// Nothing on screen, which is what the command line has.
package struct FixedScreen: ContextEngine {
    let context: AppContext

    package init(context: AppContext = AppContext()) { self.context = context }

    package func currentContext() async -> AppContext { context }
}

/// Takes the words and puts them nowhere; whoever runs the pipeline reads them from its outcome.
package struct UnseenInserter: TextInserting {
    package init() {}

    package func insert(_ text: String) async throws(TextInsertionError) -> InsertionAttempt {
        InsertionAttempt(.pasteboard)
    }
}
