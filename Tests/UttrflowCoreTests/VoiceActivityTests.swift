// Tests for VoiceActivity and AudioSamples.speechOnly.

import Foundation
import Testing

@testable import UttrflowCore

/// Signals shaped like the recordings this has to tell apart.
private enum Signal {
    static let rate = 16_000

    static func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * Double(rate)))
    }

    /// Stationary noise at one level, which is what a fan or a hissing microphone is.
    static func noise(_ seconds: Double, level: Float, seed: UInt64 = 1) -> [Float] {
        var state = seed &+ 0x9E37_79B9_7F4A_7C15
        return (0..<Int(seconds * Double(rate))).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (Float(state >> 40) / Float(1 << 24) - 0.5) * 2 * level
        }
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

    static func scaledToRMS(_ samples: [Float], decibels: Double) -> [Float] {
        let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
        let target = Float(pow(10, decibels / 20))
        return samples.map { $0 * target / rms }
    }
}

@Suite("VoiceActivity")
struct VoiceActivityTests {
    @Test("hears nothing in digital silence")
    func rejectsSilence() {
        #expect(VoiceActivity.speechRange(in: Signal.silence(20), sampleRate: Signal.rate) == nil)
    }

    @Test("hears nothing in a quiet room")
    func rejectsQuietRoom() {
        let room = Signal.noise(20, level: 0.002)
        #expect(VoiceActivity.speechRange(in: room, sampleRate: Signal.rate) == nil)
    }

    @Test("hears nothing in a hissing microphone, which is above the absolute floor")
    func rejectsLoudHiss() {
        let hiss = Signal.noise(20, level: 0.04)
        #expect(hiss.contains { Swift.abs($0) > VoiceActivity.absoluteFloor })
        #expect(VoiceActivity.speechRange(in: hiss, sampleRate: Signal.rate) == nil)
    }

    @Test("keeps clean speech at -52 dBFS over digital silence")
    func keepsQuietSpeechOverSilence() {
        let quietSpeech = Signal.scaledToRMS(Signal.speech(3), decibels: -52)
        let audio = Signal.silence(1) + quietSpeech + Signal.silence(1)
        #expect(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate) != nil)
    }

    @Test("keeps clean speech at -50 and -55 dBFS over -65 dBFS room noise")
    func keepsQuietSpeechOverRoomNoise() {
        for speechLevel in [-50.0, -55.0] {
            let roomNoise = Signal.scaledToRMS(Signal.noise(5, level: 1), decibels: -65)
            let quietSpeech = Signal.scaledToRMS(Signal.speech(3), decibels: speechLevel)
            var audio = roomNoise
            for (offset, sample) in quietSpeech.enumerated() {
                audio[Signal.rate + offset] += sample
            }

            #expect(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate) != nil)
        }
    }

    @Test("keeps clean speech at -52 dBFS over -70 dBFS noise")
    func keepsQuietSpeechOverQuietNoise() {
        let noise = Signal.scaledToRMS(Signal.noise(5, level: 1), decibels: -70)
        let quietSpeech = Signal.scaledToRMS(Signal.speech(3), decibels: -52)
        var audio = noise
        for (offset, sample) in quietSpeech.enumerated() {
            audio[Signal.rate + offset] += sample
        }
        #expect(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate) != nil)
    }

    @Test("still rejects digital silence and noise at -60, -45, and -35 dBFS")
    func rejectsSilenceAndNoiseAtAcceptedFloor() {
        #expect(VoiceActivity.speechRange(in: Signal.silence(20), sampleRate: Signal.rate) == nil)
        for level in [-60.0, -45.0, -35.0] {
            let noise = Signal.scaledToRMS(Signal.noise(20, level: 1), decibels: level)
            #expect(VoiceActivity.speechRange(in: noise, sampleRate: Signal.rate) == nil)
        }
    }

    @Test("keeps evenly-spoken speech, which is as stationary as noise is")
    func keepsSteadySpeech() {
        // Loudness decides where stationarity cannot, in favour of keeping the words.
        #expect(VoiceActivity.speechRange(in: Signal.speech(3), sampleRate: Signal.rate) != nil)
    }

    @Test("keeps the whole recording when it is loud but holds no run long enough to be a word")
    func keepsClippedBurstsWhole() {
        var audio: [Float] = []
        for _ in 0..<12 {
            audio += Signal.speech(0.04)
            audio += Signal.silence(0.3)
        }
        let range = VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate)
        #expect(range == 0..<audio.count)
    }

    @Test("the percentile of no loudness is zero")
    func percentileOfNothing() {
        #expect(VoiceActivity.percentile([], 0.5) == 0)
    }

    @Test("hears nothing in an empty recording")
    func rejectsEmpty() {
        #expect(VoiceActivity.speechRange(in: [], sampleRate: Signal.rate) == nil)
    }

    @Test("finds speech and reports a range covering it")
    func findsSpeech() throws {
        let range = try #require(
            VoiceActivity.speechRange(in: Signal.speech(3), sampleRate: Signal.rate))
        #expect(range.count > Signal.rate * 2)
    }

    @Test("trims the silence around speech, keeping the speech itself")
    func trimsSurroundingSilence() throws {
        let audio = Signal.silence(4) + Signal.speech(3) + Signal.silence(5)
        let range = try #require(
            VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))

        // Inside the silence on each side, and around the speech on both.
        #expect(range.lowerBound > Signal.rate * 3)
        #expect(range.lowerBound <= Signal.rate * 4)
        #expect(range.upperBound >= Signal.rate * 7)
        #expect(range.upperBound < Signal.rate * 8)
    }

    @Test("keeps a margin either side so no onset is clipped")
    func keepsAMargin() throws {
        let leadIn = 4.0
        let audio = Signal.silence(leadIn) + Signal.speech(3) + Signal.silence(4)
        let range = try #require(
            VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))

        let speechStart = Int(leadIn * Double(Signal.rate))
        #expect(range.lowerBound < speechStart)
        #expect(speechStart - range.lowerBound <= Int(VoiceActivity.margin * Double(Signal.rate)) + 1)
    }

    @Test("hears speech spoken over a noisy room")
    func findsSpeechOverNoise() throws {
        let room = Signal.noise(10, level: 0.01)
        var audio = room
        for (offset, sample) in Signal.speech(3, level: 0.3).enumerated() {
            audio[Signal.rate * 3 + offset] += sample
        }
        let range = try #require(
            VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))
        #expect(range.lowerBound < Signal.rate * 4)
        #expect(range.upperBound > Signal.rate * 5)
    }

    /// One expression, so the cap can never again be in one reader of it and not the other.
    @Test("the loudness a frame must reach is floored at silence and capped at ordinary speech")
    func thresholdIsFlooredAndCapped() {
        #expect(VoiceActivity.threshold(forFloor: 0) == VoiceActivity.absoluteFloor)
        #expect(VoiceActivity.threshold(forFloor: 0.004) == 0.004 * VoiceActivity.signalToNoise)
        #expect(VoiceActivity.threshold(forFloor: 0.2) == VoiceActivity.assumedSpeechLevel)
    }

    /// A piece of a long dictation is mostly speech, so its own quiet frames are not the room it was spoken in.
    @Test("keeps a quiet word at the head of a recording whose own quiet frames are loud")
    func keepsAQuietWordOverALoudFloor() throws {
        var audio = Signal.noise(6, level: 0.035)
        for (offset, sample) in Signal.speech(0.4, level: 0.08).enumerated() {
            audio[Signal.rate * 3 / 10 + offset] += sample
        }
        for (offset, sample) in Signal.speech(2, level: 0.3).enumerated() {
            audio[Signal.rate * 2 + offset] += sample
        }
        let range = try #require(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))

        // Uncapped, three times this recording's tenth percentile sits above the quiet word and cuts it off.
        #expect(range.lowerBound <= Signal.rate * 3 / 10)
    }

    @Test("a single click is too short to be a word")
    func rejectsAClick() {
        var audio = Signal.silence(20)
        for index in 0..<(Signal.rate / 100) { audio[Signal.rate * 5 + index] = 0.6 }
        #expect(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate) == nil)
    }

    /// A burst of tone `seconds` long, the loudness of a word.
    private func word(_ seconds: Double) -> [Float] { Signal.speech(seconds, level: 0.3) }

    @Test("keeps short words ahead of the first long one, which are speech and not clicks")
    func keepsShortWordsAheadOfALongOne() throws {
        // "Put the keys": two words under the 120 ms that tells a word from a click, 60 ms apart.
        let audio =
            Signal.silence(1) + word(0.1) + Signal.silence(0.06) + word(0.1) + Signal.silence(0.06)
            + word(0.5) + Signal.silence(1)
        let range = try #require(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))

        // The first word starts at 1 s; what is kept ahead of it is lead-in, not a word cut off.
        #expect(range.lowerBound <= Signal.rate)
    }

    @Test("keeps short words after the last long one")
    func keepsShortWordsAfterALongOne() throws {
        let audio =
            Signal.silence(1) + word(0.5) + Signal.silence(0.06) + word(0.1) + Signal.silence(0.06)
            + word(0.1) + Signal.silence(1)
        let range = try #require(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))

        #expect(range.upperBound >= Signal.rate + Int(0.82 * Double(Signal.rate)))
    }

    @Test("still drops a click that no word is within the margin of")
    func dropsAClickFarFromSpeech() throws {
        let audio = Signal.silence(1) + word(0.05) + Signal.silence(1) + word(0.5) + Signal.silence(1)
        let range = try #require(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))

        #expect(range.lowerBound > Signal.rate * 3 / 2)
    }

    @Test("quiet longer than the margin parts a short word from the speech after it")
    func quietLongerThanTheMarginDoesNotBridge() throws {
        let audio = Signal.silence(1) + word(0.1) + Signal.silence(0.5) + word(0.5) + Signal.silence(1)
        let range = try #require(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))

        #expect(range.lowerBound > Signal.rate * 6 / 5)
    }

    @Test("speech still running when the recording ends is kept")
    func keepsSpeechRunningToTheEnd() throws {
        let audio = Signal.silence(3) + Signal.speech(3)
        let range = try #require(
            VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate))
        #expect(range.upperBound == audio.count)
    }

    @Test("a non-finite sample cannot pin the meter and pass silence off as speech")
    func ignoresNonFiniteSamples() {
        var audio = Signal.silence(20)
        audio[Signal.rate] = .infinity
        audio[Signal.rate + 1] = .nan
        #expect(VoiceActivity.speechRange(in: audio, sampleRate: Signal.rate) == nil)
    }
}

@Suite("AudioSamples.speechOnly")
struct IsolatedSpeechTests {
    @Test("reports where in the recording the speech began")
    func reportsOffset() throws {
        let audio = AudioSamples.canonical(Signal.silence(4) + Signal.speech(3) + Signal.silence(4))
        let speech = try #require(audio.speechOnly())

        #expect(speech.start == .seconds(2))
        #expect(speech.audio.duration < audio.duration)
    }

    @Test("keeps an ending that trails off in bursts too short and too far apart to be found as speech")
    func keepsAQuietEnding() throws {
        let burst = Signal.speech(0.06, level: 0.3)
        let trailingOff = Signal.silence(0.4) + burst + Signal.silence(0.4) + burst
        let audio = AudioSamples.canonical(Signal.speech(3) + trailingOff + Signal.silence(5))
        let speech = try #require(audio.speechOnly())

        let ending = Signal.speech(3).count + trailingOff.count
        #expect(speech.audio.samples.count >= ending)
        #expect(speech.audio.samples.count < audio.samples.count)
    }

    @Test("keeps an opening that starts in bursts too short and too far apart to be found as speech")
    func keepsAQuietOpening() throws {
        let burst = Signal.speech(0.06, level: 0.3)
        let audio = AudioSamples.canonical(
            Signal.silence(5) + burst + Signal.silence(0.4) + burst + Signal.silence(0.4) + Signal.speech(3))
        let speech = try #require(audio.speechOnly())

        #expect(speech.start > .zero)
        #expect(speech.start <= .seconds(5))
    }

    @Test("counts the speech found, not the quiet kept around it")
    func spokenDurationLeavesOutTheQuiet() throws {
        let audio = AudioSamples.canonical(Signal.silence(4) + Signal.speech(3) + Signal.silence(4))
        let speech = try #require(audio.speechOnly())

        #expect(speech.spoken == .seconds(3.4))
        #expect(speech.audio.duration == .seconds(7))
    }

    @Test("answers nothing for a recording with no speech in it")
    func answersNothingForSilence() {
        #expect(AudioSamples.canonical(Signal.silence(20)).speechOnly() == nil)
    }

    @Test("a DC offset is not loudness, so quiet speech on an offset microphone is still found")
    func dcOffsetIsNotLoudness() throws {
        let room = Signal.noise(2, level: 0.0006)
        let quiet = room + Signal.speech(2, level: 0.01) + room
        let offset = quiet.map { $0 + 0.01 }
        let range = try #require(VoiceActivity.speechRange(in: offset, sampleRate: Signal.rate))
        #expect(range.lowerBound > Signal.rate && range.upperBound < 5 * Signal.rate)
    }
}
