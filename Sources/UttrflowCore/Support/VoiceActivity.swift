/// Finds the speech inside a recording, and says when there is none. See `Docs/silence.md`.
public enum VoiceActivity: Sendable {
    /// Loudness is measured over frames this long, in seconds.
    static let frameDuration = 0.02

    /// A frame below this level is silence, at about -90 dBFS.
    static let absoluteFloor: Float = 0.0000316

    /// Speech is this many times louder than the room around it.
    static let signalToNoise: Float = 3

    /// A burst shorter than this is a click or a bump rather than a word, in seconds.
    static let minimumSpeech = 0.12

    /// Above this, audio is speech whatever its shape, at about -26 dBFS.
    static let assumedSpeechLevel: Float = 0.05

    /// The frame percentile that stands for the room, below the speech.
    static let floorPercentile = 0.1

    /// The frame percentile that stands for the speech, above the odd click.
    static let ceilingPercentile = 0.95

    /// Audio kept either side of the speech, in seconds, so no onset is clipped.
    static let margin = 0.2

    /// Quiet the recogniser also hears either side, in seconds, since a voice trailing off can pass for it.
    static let quietEdge = 1.8

    /// Counts samples read while a test has it bound, so the cost of an analysis is bounded by work rather than time.
    @TaskLocal package static var samplesRead: WorkTally?

    /// The loudness a frame must reach to be speech: above the room by a margin, and never above ordinary speech.
    static func threshold(forFloor floor: Float) -> Float {
        Swift.max(absoluteFloor, Swift.min(floor * signalToNoise, assumedSpeechLevel))
    }

    /// The samples worth transcribing, or `nil` when the recording holds no speech.
    public static func speechRange(in samples: [Float], sampleRate: Int) -> Range<Int>? {
        let frameLength = max(1, Int(frameDuration * Double(sampleRate)))
        let loudness = frameLoudness(of: samples, frameLength: frameLength)
        guard loudness.count >= 2 else { return nil }

        let sorted = loudness.sorted()
        let floor = percentile(sorted, floorPercentile)
        let ceiling = percentile(sorted, ceilingPercentile)

        // A very quiet recording fails the first test; a fan fails the second.
        guard ceiling >= absoluteFloor else { return nil }
        guard ceiling >= assumedSpeechLevel || ceiling >= floor * signalToNoise else { return nil }

        let threshold = threshold(forFloor: floor)
        let minimumFrames = Swift.max(1, Int(minimumSpeech / frameDuration))
        // Quiet of at most the margin does not part a short word from the words after it.
        let bridge = Int(Self.margin / frameDuration)
        guard
            let voiced = voicedFrames(
                in: loudness, above: threshold, lasting: minimumFrames, bridging: bridge)
        else {
            // Loud and modulated, but no run long enough to point at: keep all of it.
            return samples.isEmpty ? nil : 0..<samples.count
        }

        let margin = Int(Self.margin * Double(sampleRate))
        let start = Swift.max(0, voiced.lowerBound * frameLength - margin)
        let end = Swift.min(samples.count, voiced.upperBound * frameLength + margin)
        return start < end ? start..<end : nil
    }

    /// How long `samples` have been quiet since their last speech, or `nil` when they hold none.
    public static func trailingSilence(in samples: [Float], sampleRate: Int) -> Duration? {
        let frameLength = max(1, Int(frameDuration * Double(sampleRate)))
        let loudness = frameLoudness(of: samples, frameLength: frameLength)
        let threshold = threshold(forFloor: percentile(loudness.sorted(), floorPercentile))
        let minimumFrames = Swift.max(1, Int(minimumSpeech / frameDuration))
        guard let voiced = voicedFrames(in: loudness, above: threshold, lasting: minimumFrames)
        else { return nil }
        let quiet = samples.count - voiced.upperBound * frameLength
        return .seconds(Double(quiet) / Double(sampleRate))
    }

    /// The quiet between one stretch of speech and the next, as sample ranges in order.
    public static func quietRuns(in samples: [Float], sampleRate: Int) -> [Range<Int>] {
        let frameLength = max(1, Int(frameDuration * Double(sampleRate)))
        let loudness = frameLoudness(of: samples, frameLength: frameLength)
        let threshold = threshold(forFloor: percentile(loudness.sorted(), floorPercentile))
        let minimumFrames = Swift.max(1, Int(minimumSpeech / frameDuration))
        let words = loudRuns(in: loudness, above: threshold).filter { $0.count >= minimumFrames }
        return zip(words, words.dropFirst()).map { $0.upperBound * frameLength..<$1.lowerBound * frameLength }
    }

    /// How long `samples` are quiet before their first speech and after their last, or `nil` when they hold none.
    package static func edgeSilence(
        in samples: [Float], sampleRate: Int
    ) -> (leading: Duration, trailing: Duration)? {
        let frameLength = max(1, Int(frameDuration * Double(sampleRate)))
        let loudness = frameLoudness(of: samples, frameLength: frameLength)
        let threshold = threshold(forFloor: percentile(loudness.sorted(), floorPercentile))
        let minimumFrames = Swift.max(1, Int(minimumSpeech / frameDuration))
        guard let voiced = voicedFrames(in: loudness, above: threshold, lasting: minimumFrames)
        else { return nil }
        let rate = Double(sampleRate)
        return (
            .seconds(Double(voiced.lowerBound * frameLength) / rate),
            .seconds(Double(samples.count - voiced.upperBound * frameLength) / rate)
        )
    }

    /// Whether any whole frame in `samples` reaches ``absoluteFloor``, stopping at the first one.
    static func hasSpeech(in samples: ArraySlice<Float>, frameLength: Int) -> Bool {
        var start = samples.startIndex
        while start + frameLength <= samples.endIndex {
            var sum: Float = 0
            for index in start..<(start + frameLength) {
                let sample = samples[index]
                if sample.isFinite { sum += sample * sample }
            }
            samplesRead?.record(frameLength)
            if (sum / Float(frameLength)).squareRoot() >= absoluteFloor { return true }
            start += frameLength
        }
        return false
    }

    /// Root-mean-square loudness of each whole frame about its own mean, so a DC offset is not loudness.
    static func frameLoudness(of samples: [Float], frameLength: Int) -> [Float] {
        var loudness: [Float] = []
        loudness.reserveCapacity(samples.count / frameLength)
        var start = 0
        while start + frameLength <= samples.count {
            var sum: Float = 0
            var squares: Float = 0
            for index in start..<(start + frameLength) {
                let sample = samples[index]
                // A `nan` from a misbehaving driver compares false against every threshold.
                if sample.isFinite {
                    sum += sample
                    squares += sample * sample
                }
            }
            samplesRead?.record(frameLength)
            let mean = sum / Float(frameLength)
            loudness.append(Swift.max(0, squares / Float(frameLength) - mean * mean).squareRoot())
            start += frameLength
        }
        return loudness
    }

    /// The value at `fraction` through an already-sorted list.
    static func percentile(_ sorted: [Float], _ fraction: Double) -> Float {
        guard !sorted.isEmpty else { return 0 }
        let index = Int((Double(sorted.count - 1) * fraction).rounded())
        return sorted[Swift.min(Swift.max(index, 0), sorted.count - 1)]
    }

    /// Runs of frames at or above `threshold`; a run still open at the end counts, as speech need not stop first.
    private static func loudRuns(in loudness: [Float], above threshold: Float) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        var runStart: Int?
        for (index, value) in loudness.enumerated() {
            if value >= threshold {
                if runStart == nil { runStart = index }
            } else if let start = runStart {
                runs.append(start..<index)
                runStart = nil
            }
        }
        if let start = runStart { runs.append(start..<loudness.count) }
        return runs
    }

    /// First to last frame of speech: runs above `threshold`, joined over `bridging` quiet frames, one a word.
    private static func voicedFrames(
        in loudness: [Float], above threshold: Float, lasting minimumFrames: Int, bridging: Int = 0
    ) -> Range<Int>? {
        let runs = loudRuns(in: loudness, above: threshold)
        var first: Int?
        var last: Int?
        var cluster: Range<Int>?
        var holdsAWord = false
        func close() {
            guard let cluster, holdsAWord else { return }
            if first == nil { first = cluster.lowerBound }
            last = cluster.upperBound
        }
        for run in runs {
            if let open = cluster, run.lowerBound - open.upperBound <= bridging {
                cluster = open.lowerBound..<run.upperBound
            } else {
                close()
                cluster = run
                holdsAWord = false
            }
            if run.count >= minimumFrames { holdsAWord = true }
        }
        close()
        guard let first, let last else { return nil }
        return first..<last
    }
}

/// Speech cut out of a longer recording, and where in it the cut began.
public struct IsolatedSpeech: Sendable, Equatable {
    /// The speech, with the quiet kept either side of it.
    public let audio: AudioSamples
    /// How far into the recording the audio starts, so timings can be put back.
    public let start: Duration
    /// How long the speech found lasts, without the quiet kept around it.
    public let spoken: Duration

    /// Speech with the offset of its cut and the length of the speech inside it.
    public init(audio: AudioSamples, start: Duration, spoken: Duration) {
        self.audio = audio
        self.start = start
        self.spoken = spoken
    }
}

/// The trim a recording goes through before transcription.
extension AudioSamples {
    /// The speech in this recording, or `nil` when it holds none.
    public func speechOnly() -> IsolatedSpeech? {
        guard let found = VoiceActivity.speechRange(in: samples, sampleRate: sampleRate) else { return nil }
        let rate = Double(sampleRate)
        let edge = Int(VoiceActivity.quietEdge * rate)
        let start = Swift.max(0, found.lowerBound - edge)
        let end = Swift.min(samples.count, found.upperBound + edge)
        guard let audio = AudioSamples(samples: Array(samples[start..<end]), sampleRate: sampleRate)
        else { return nil }
        return IsolatedSpeech(
            audio: audio,
            start: .seconds(Double(start) / rate),
            spoken: .seconds(Double(found.count) / rate))
    }
}
