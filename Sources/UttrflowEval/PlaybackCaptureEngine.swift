// The stand-ins that let a file be dictated through the real pipeline: a microphone, a screen and a field.
import UttrflowAudio
package import UttrflowCore

/// A microphone that plays a file at real time, a step at each look, or all at once.
package actor PlaybackCaptureEngine: AudioCaptureEngine {
    private let audio: AudioSamples
    private let realTime: Bool
    /// How much more is heard at each look, where the reading of the audio sets the time.
    private let step: Duration?
    private var stepped = 0
    private var ending: CheckedContinuation<Void, Never>?
    private let accumulator = SampleAccumulator()
    private var currentState: AudioCaptureState = .idle
    private var feeder: Task<Void, Never>?

    package init(audio: AudioSamples, realTime: Bool = true, step: Duration? = nil) {
        self.step = step
        self.audio = audio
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
        guard step == nil else {
            stepped = 0
            return
        }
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
        guard step != nil, stepped < audio.samples.count else { return }
        await withCheckedContinuation { ending = $0 }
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
        guard currentState == .recording else { return .empty }
        return .canonical(accumulator.snapshot)
    }

    package func capturedSoFar(from start: Int) async -> AudioSamples {
        guard currentState == .recording else { return .empty }
        hearMore()
        return .canonical(accumulator.samples(from: start))
    }
}

extension PlaybackCaptureEngine {
    /// Plays the next step, and lets the key come up with the last one.
    private func hearMore() {
        guard let step, stepped < audio.samples.count else { return }
        let end = min(stepped + Int(step.inSeconds * Double(audio.sampleRate)), audio.samples.count)
        accumulator.append(Array(audio.samples[stepped..<end]))
        stepped = end
        guard stepped == audio.samples.count else { return }
        ending?.resume()
        ending = nil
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
