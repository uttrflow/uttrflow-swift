// Tests for SpeechWindowing.

import Foundation
import Testing

@testable import UttrflowCore

/// Recordings shaped like the pauses a windowing has to find.
private enum Take {
    static let rate = 16_000

    static func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * Double(rate)))
    }

    /// A tone that swells and fades the way a spoken phrase does, never reaching zero.
    static func speech(_ seconds: Double, level: Float = 0.3) -> [Float] {
        let count = Int(seconds * Double(rate))
        return (0..<count).map { index in
            let time = Double(index) / Double(rate)
            let envelope = Float(0.7 + 0.3 * sin(2 * .pi * 3 * time))
            return level * envelope * Float(sin(2 * .pi * 180 * time))
        }
    }

    static func speech(envelope: [Float]) -> [Float] {
        envelope.enumerated().flatMap { frame, level in
            (0..<(rate / 50)).map { sample in
                level * Float(sin(2 * .pi * 180 * Double(frame * (rate / 50) + sample) / Double(rate)))
            }
        }
    }

    static func seconds(_ samples: Int) -> Double { Double(samples) / Double(rate) }
}

@Suite("SpeechWindowing")
struct SpeechWindowingTests {
    private let windowing = SpeechWindowing.standard

    /// The ends of every window but the last, in seconds.
    private func cuts(_ audio: [Float]) -> [Double] {
        windowing.windows(in: audio, sampleRate: Take.rate).dropLast().map { Take.seconds($0.upperBound) }
    }

    @Test("a recording the recogniser can hold is one window, however many pauses it has")
    func shortRecordingsAreNeverCut() {
        let paused = Take.speech(7) + Take.silence(3) + Take.speech(7) + Take.silence(2) + Take.speech(7)
        #expect(windowing.windows(in: paused, sampleRate: Take.rate) == [0..<paused.count])
        let exact = Take.speech(30)
        #expect(windowing.windows(in: exact, sampleRate: Take.rate) == [0..<exact.count])
    }

    @Test("nothing recorded, or no sample rate, is no window")
    func emptyRecordings() {
        #expect(windowing.windows(in: [], sampleRate: Take.rate).isEmpty)
        #expect(windowing.windows(in: Take.speech(1), sampleRate: 0).isEmpty)
    }

    @Test("cuts in the middle of the longest pause a window can end at")
    func cutsAtTheLongestPause() {
        let audio =
            Take.speech(17) + Take.silence(0.5) + Take.speech(4) + Take.silence(1.4) + Take.speech(4)
            + Take.silence(0.5) + Take.speech(12)
        #expect(cuts(audio).count == 1)
        #expect(cuts(audio).allSatisfy { abs($0 - 22.2) < 0.05 })
    }

    @Test("of two equal pauses, the later one makes the longer window")
    func prefersTheLaterOfEqualPauses() {
        let audio =
            Take.speech(17) + Take.silence(1) + Take.speech(6) + Take.silence(1) + Take.speech(16)
        #expect(cuts(audio).count == 1)
        #expect(cuts(audio).allSatisfy { abs($0 - 24.5) < 0.05 })
    }

    @Test("a long pause before the comfortable length does not make a short window")
    func ignoresAnEarlyPause() {
        let audio = Take.speech(6) + Take.silence(3) + Take.speech(12) + Take.silence(0.4) + Take.speech(15)
        #expect(cuts(audio).count == 1)
        #expect(cuts(audio).allSatisfy { abs($0 - 21.2) < 0.05 })
    }

    @Test("unbroken speech is cut at its quietest stretch rather than a stop closure inside a word")
    func hardCutPrefersQuietStretch() throws {
        var envelope = (0..<(32 * 50)).map { frame in
            frame % 20 < 15 ? Float(0.1) : Float(0.06)
        }
        envelope[20 * 50 + 10] = 0.004
        envelope[20 * 50 + 11] = 0.004
        for frame in (22 * 50 + 13)..<(22 * 50 + 20) { envelope[frame] = 0.02 }
        let cut = try #require(cuts(Take.speech(envelope: envelope)).first)
        #expect(cut >= 22.2 && cut <= 22.42)
    }

    @Test("ninety seconds with no pause is tiled in windows the recogniser can hold")
    func unbrokenSpeechIsTiled() {
        let audio = Take.speech(90)
        let windows = windowing.windows(in: audio, sampleRate: Take.rate)
        #expect(windows.allSatisfy { Take.seconds($0.count) <= 30 })
        #expect(windows.dropLast().allSatisfy { Take.seconds($0.count) >= 15 })
        #expect(windows.first?.lowerBound == 0 && windows.last?.upperBound == audio.count)
        #expect(zip(windows, windows.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
    }

    /// Issue 2319: one short word between long pauses is decoded with its neighbours rather than alone.
    @Test("never leaves a last window holding only a short word")
    func neverStrandsAShortWord() {
        let audio =
            Take.speech(18) + Take.silence(0.5) + Take.speech(10) + Take.silence(1.5) + Take.speech(0.3)
            + Take.silence(2)
        #expect(cuts(audio).count == 1)
        #expect(cuts(audio).allSatisfy { abs($0 - 18.25) < 0.05 })
    }

    @Test("a long silence after the last word is not cut again and again")
    func silentTailIsOneWindow() {
        let audio = Take.speech(20) + Take.silence(200)
        #expect(windowing.windows(in: audio, sampleRate: Take.rate).count == 2)
        let quiet = Take.silence(200)
        #expect(windowing.windows(in: quiet, sampleRate: Take.rate) == [0..<quiet.count])
    }

    @Test("still cuts when the only speech is past the recogniser's window")
    func cutsAheadOfLateSpeech() {
        let audio = Take.silence(40) + Take.speech(3)
        #expect(cuts(audio).count == 1)
        #expect(cuts(audio).allSatisfy { $0 >= 15 && $0 <= 30 })
    }

    @Test("windowing a finished recording does not slow down quadratically with its length")
    func windowsScalesLinearly() {
        /// The CPU time this thread spends windowing `seconds` of speech, least of three, so waiting for a core is not counted.
        func cost(_ seconds: Double) -> UInt64 {
            let audio = Take.speech(seconds, level: 0.3)
            let runs = (0..<3).map { _ in
                let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
                _ = windowing.windows(in: audio, sampleRate: Take.rate)
                return clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start
            }
            return runs.min() ?? 0
        }
        let short = cost(30)
        let long = cost(240)
        // Eight times the audio costs about ten times the work when linear, and over thirty times when quadratic.
        #expect(long < short * 20, "30 s took \(short) ns of CPU, 240 s took \(long) ns")
    }

    /// A microphone change 40% into a minute of unbroken speech, where no pause offers a cut.
    @Test("no window spans a discontinuity, and one ends exactly on it")
    func discontinuityEndsAWindow() {
        let audio = Take.speech(60)
        let change = audio.count * 2 / 5
        let windows = windowing.windows(in: audio, sampleRate: Take.rate, boundaries: [change])

        #expect(windows.contains { $0.upperBound == change })
        #expect(!windows.contains { $0.lowerBound < change && $0.upperBound > change })
        #expect(windows.first?.lowerBound == 0 && windows.last?.upperBound == audio.count)
    }

    @Test("a word or two after a discontinuity is not joined to the window before it")
    func fragmentAfterDiscontinuityStaysApart() {
        let audio = Take.speech(6) + Take.speech(0.3)
        let change = Take.speech(6).count
        let windows = windowing.windows(in: audio, sampleRate: Take.rate, boundaries: [change])

        #expect(windows == [0..<change, change..<audio.count])
    }
}
