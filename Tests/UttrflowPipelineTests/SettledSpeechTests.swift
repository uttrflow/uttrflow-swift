// Tests which words of a reading are settled while the key is held, and where the audio is cut after them.
import Foundation
import Testing

@testable import UttrflowCore
@testable import UttrflowPipeline

@Suite("Settled speech")
struct SettledSpeechTests {
    private static let rate = AudioSamples.canonicalSampleRate

    /// Half a second for each word, the last tenth of it quiet, and what a recogniser that times them would write.
    private static func said(_ text: String) -> (heard: Transcription, audio: AudioSamples) {
        let words = text.spokenWords.map(String.init)
        let word: [Float] = (0..<rate / 2).map { index in
            guard index < rate * 3 / 8 else { return 0 }
            return 0.3 * Float(sin(Double(index) * 0.07))
        }
        let samples = Array(repeating: word, count: words.count).flatMap(\.self)
        let timed = words.enumerated().map {
            TranscribedWord(
                text: $1, confidence: 1, start: .milliseconds(500 * $0), end: .milliseconds(500 * $0 + 375))
        }
        let segment = TranscriptionSegment(
            text: text, start: .zero, end: .milliseconds(500 * words.count), words: timed)
        return (Transcription(text: text, segments: [segment]), .canonical(samples))
    }

    private static func settled(_ text: String, after before: String) -> SettledSpeech? {
        let (heard, audio) = said(text)
        return SettledSpeech(in: heard, agreeingWith: before.spokenWords.map(String.init), of: audio)
    }

    @Test("a sentence is settled once two readings agree on it and on the start of the next")
    func agreedSentence() throws {
        let text = "We moved the pump. Then we cleaned the filter"
        let settled = try #require(Self.settled(text, after: "We moved the pump. Then we"))
        #expect(settled.words == 4)
        let quiet = (Self.rate * 15 / 8)...(Self.rate * 2)
        #expect(quiet.contains(settled.samples), "the cut falls in the quiet between the two words")
    }

    @Test(
        "a sentence nothing confirms stays open",
        arguments: [
            ("We moved the pump. Then we cleaned", ""),
            ("We moved the pump. Then we cleaned", "We moved the pump and then"),
            ("We moved the pump. Then we cleaned", "We moved the pump. When"),
            ("We moved the pump and then we cleaned", "We moved the pump and then we cleaned"),
            ("We met Dr. Example in the hall", "We met Dr. Example in the hall"),
        ])
    func openSentence(text: String, before: String) {
        #expect(Self.settled(text, after: before) == nil)
    }

    @Test("long audio with no sentence end is settled at the last clause both readings hold")
    func longAudioSettlesAtAClause() throws {
        let clause = "we moved the pump and the filter and the hose, then "
        let text = clause + "we cleaned the floor and the wall and the window near the door"
        let settled = try #require(Self.settled(text, after: text))
        #expect(settled.words == 10)
    }

    @Test("audio past the longest disputed length is settled though the readings differ")
    func disputedAudioIsSettled() {
        let text = Array(repeating: "and we moved the pump", count: 9).joined(separator: " ")
        #expect(Self.settled(text, after: "something else") != nil)
    }

    @Test("a reading without word times settles nothing")
    func untimedReading() {
        let audio = Self.said("We moved the pump. Then we cleaned").audio
        let heard = Transcription(text: "We moved the pump. Then we cleaned")
        #expect(SettledSpeech(in: heard, agreeingWith: ["We"], of: audio) == nil)
    }

    @Test("a reading split at a settled word keeps every word once, with its time")
    func splitKeepsEveryWord() {
        let heard = Self.said("We moved the pump. Then we cleaned").heard
        let (before, after) = heard.split(afterWord: 4)
        #expect(before.text == "We moved the pump.")
        #expect(after.text == "Then we cleaned")
        #expect(
            (before.segments + after.segments).flatMap(\.words) == heard.segments.flatMap(\.words))
    }
}
