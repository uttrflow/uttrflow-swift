/// Cuts a finished recording into windows the recogniser can hold, each cut in real silence. See `Docs/early-transcription.md`.
public struct SpeechWindowing: Sendable, Equatable {
    /// A cut never falls sooner than this after its window began, in seconds.
    public var comfortableLength: Double

    /// A window never holds more than this, which is the recogniser's own window, in seconds.
    public var maximumLength: Double

    /// A cut never leaves a last window holding some speech but less than this, in seconds.
    public var minimumSpeech: Double

    /// A quiet stretch shorter than this is a stop closure inside a word rather than a gap, in seconds.
    static let shortestGap = 0.12

    public init(comfortableLength: Double = 15, maximumLength: Double = 30, minimumSpeech: Double = 0.8) {
        self.comfortableLength = comfortableLength
        self.maximumLength = maximumLength
        self.minimumSpeech = minimumSpeech
    }

    /// The windowing the product ships with.
    public static let standard = SpeechWindowing()

    /// The windows that tile the recording in order, none spanning one of `boundaries`, where the audio is discontinuous.
    public func windows(in samples: [Float], sampleRate: Int, boundaries: [Int] = []) -> [Range<Int>] {
        guard sampleRate > 0, !samples.isEmpty else { return [] }
        let edges = [0] + boundaries.filter { $0 > 0 && $0 < samples.count }.sorted() + [samples.count]
        return zip(edges, edges.dropFirst()).filter { $0 < $1 }.flatMap { start, end in
            tile(Array(samples[start..<end]), sampleRate: sampleRate)
                .map { $0.lowerBound + start..<$0.upperBound + start }
        }
    }

    /// The first window of audio still being recorded, once nothing said later can move its cut; nil until then.
    package func settledWindow(in samples: [Float], sampleRate: Int, boundaries: [Int] = []) -> Range<Int>? {
        guard sampleRate > 0 else { return nil }
        // A stretch the microphone has left is complete, so its cuts are already the final ones.
        if let edge = boundaries.filter({ $0 > 0 && $0 < samples.count }).min() {
            return tile(Array(samples[..<edge]), sampleRate: sampleRate).first
        }
        guard samples.count > Int(maximumLength * Double(sampleRate)) else { return nil }
        let frameLength = Swift.max(1, Int(VoiceActivity.frameDuration * Double(sampleRate)))
        let loudness = VoiceActivity.frameLoudness(of: samples, frameLength: frameLength)
        let end = reach(in: loudness, from: 0)
        let threshold = threshold(of: loudness[..<end])
        // A last word can still forbid a cut until this much speech follows every place the cut could fall.
        guard loudness[end...].count(where: { $0 >= threshold }) >= Swift.max(1, frames(minimumSpeech)) else {
            return nil
        }
        return 0..<cut(in: loudness, from: 0) * frameLength
    }

    /// The windows of one unbroken stretch of audio.
    private func tile(_ samples: [Float], sampleRate: Int) -> [Range<Int>] {
        let frameLength = Swift.max(1, Int(VoiceActivity.frameDuration * Double(sampleRate)))
        let loudness = VoiceActivity.frameLoudness(of: samples, frameLength: frameLength)
        let longest = Int(maximumLength * Double(sampleRate))
        // Audio with no speech left in it is one window, whatever its length.
        let lastHeard = loudness.lastIndex { $0 >= VoiceActivity.absoluteFloor } ?? -1
        var windows: [Range<Int>] = []
        var start = 0
        while samples.count - start * frameLength > longest, start <= lastHeard {
            let end = cut(in: loudness, from: start)
            windows.append(start * frameLength..<end * frameLength)
            start = end
        }
        windows.append(start * frameLength..<samples.count)
        return windows
    }

    /// The frame that ends the window beginning at `start`: the middle of its longest pause, else its quietest stretch.
    private func cut(in loudness: [Float], from start: Int) -> Int {
        let end = reach(in: loudness, from: start)
        let threshold = threshold(of: loudness[start..<end])
        let earliest = Swift.min(start + Swift.max(1, frames(comfortableLength)), end)
        let fragment = fragmentCuts(in: loudness, above: threshold)
        let gap = Swift.max(1, frames(Self.shortestGap))
        let pauses = quietRuns(in: loudness, within: earliest..<end, below: threshold)
            .filter { $0.count >= gap && !fragment.contains($0.middle) }
        // The later of two equal pauses makes the longer window.
        if let pause = pauses.max(by: { ($0.count, $0.lowerBound) < ($1.count, $1.lowerBound) }) {
            return pause.middle
        }
        return quietest(in: loudness, within: earliest..<end, lasting: gap, avoiding: fragment) ?? end
    }

    /// The frame no cut of the window beginning at `start` falls past.
    private func reach(in loudness: [Float], from start: Int) -> Int {
        Swift.min(loudness.count, start + Swift.max(1, frames(maximumLength)))
    }

    /// The loudness that parts speech from quiet in one window.
    private func threshold(of window: ArraySlice<Float>) -> Float {
        VoiceActivity.threshold(
            forFloor: VoiceActivity.percentile(window.sorted(), VoiceActivity.floorPercentile))
    }

    /// The cuts that would leave some speech after them, but less than ``minimumSpeech``.
    private func fragmentCuts(in loudness: [Float], above threshold: Float) -> Range<Int> {
        let enough = frames(minimumSpeech)
        guard enough > 0, let last = loudness.lastIndex(where: { $0 >= threshold }) else { return 0..<0 }
        var voiced = 0
        for index in stride(from: last, through: 0, by: -1) where loudness[index] >= threshold {
            voiced += 1
            if voiced == enough { return index + 1..<last + 1 }
        }
        return 0..<last + 1
    }

    /// The runs of frames below `threshold`, clipped to `range`.
    private func quietRuns(
        in loudness: [Float], within range: Range<Int>, below threshold: Float
    ) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        for index in range where loudness[index] < threshold {
            if let last = runs.last, last.upperBound == index {
                runs[runs.count - 1] = last.lowerBound..<index + 1
            } else {
                runs.append(index..<index + 1)
            }
        }
        return runs
    }

    /// The middle of the quietest stretch, which parts words more reliably than one stop-closure frame.
    private func quietest(
        in loudness: [Float], within range: Range<Int>, lasting length: Int, avoiding fragment: Range<Int>
    ) -> Int? {
        guard range.count >= length else { return nil }
        let starts = range.lowerBound...(range.upperBound - length)
        let whole = starts.filter { !fragment.contains($0 + length / 2) }
        let level = { (start: Int) in loudness[start..<start + length].reduce(0, +) }
        return (whole.isEmpty ? Array(starts) : whole).min { level($0) < level($1) }.map { $0 + length / 2 }
    }

    /// `seconds` as whole loudness frames.
    private func frames(_ seconds: Double) -> Int {
        Int((seconds / VoiceActivity.frameDuration).rounded())
    }
}

extension Range<Int> {
    /// The middle of the range.
    fileprivate var middle: Int { lowerBound + count / 2 }
}
