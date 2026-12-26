// Tests that the long dictations load whole and that one marked text gives what was meant, read and heard.
import Foundation
import Testing
import UttrflowCore

@testable import UttrflowEval

@Suite("Long dictations")
struct LongDictationTests {
    private func dictation(_ paragraphs: [String]) -> LongDictation {
        LongDictation(id: "x", note: "", readable: true, terms: ["cache"], paragraphs: paragraphs)
    }

    @Test("every dictation is 500 to 2,000 words, holds each of its terms and marks no run badly")
    func corpus() {
        #expect(LongDictation.all.count == 4)
        #expect(Set(LongDictation.all.map(\.id)).count == 4)
        for dictation in LongDictation.all {
            let count = WordTokens.words(dictation.written, .display).count
            #expect((500...2_000).contains(count), "\(dictation.id) has \(count) words")
            let heard = dictation.heard.map(\.text).joined(separator: " ")
            for text in [dictation.written, dictation.prompt, heard] {
                #expect(!text.contains { "{}|/\u{E000}\u{E001}".contains($0) }, "\(dictation.id)")
            }
            #expect(!dictation.written.contains("…"))
            #expect(!dictation.note.isEmpty)
            let words = SeamScore.words(dictation.written)
            let aligned = AlignedText(reference: words, written: words)
            for term in dictation.terms {
                #expect(!aligned.places(of: term).isEmpty, "\(dictation.id) never writes \(term)")
            }
        }
    }

    @Test(
        "the set to read is about fifteen minutes, English, and one of it pauses in the middle of sentences")
    func readingSet() {
        let passages = PassageSet.long.passages
        #expect(passages.count == 3)
        #expect(passages.allSatisfy { $0.language == .english && $0.written != nil })
        #expect(passages.contains { $0.prompt.contains("…") })
        let minutes = TranscriptionCorpus.estimatedReadingTime(of: passages).components.seconds / 60
        #expect((14...18).contains(minutes))
        #expect(PassageSet.standard.passages == TranscriptionCorpus.all)
    }

    @Test("a marked run gives its own text to each form, and an unmarked one the same to all")
    func forms() {
        let marked = dictation([
            "{We|Um, we} {were|was} filling the {cache|cache|cash}.", "Then {/} it stopped.",
        ])
        #expect(marked.written == "We were filling the cache.\n\nThen it stopped.")
        #expect(marked.prompt == "Um, we was filling the cache.\n\nThen … it stopped.")
        #expect(marked.heard.map(\.text) == ["Um, we was filling the cash. Then. It stopped."])
    }

    @Test("only a misheard word is doubted")
    func doubt() {
        let heard = dictation(["Clear the {cache|cache|cash box}, {now|then}."]).heard
        let words = heard.flatMap(\.segments).flatMap(\.words)
        #expect(words.filter { $0.confidence < 1 }.map(\.text) == ["cash", "box,"])
    }

    @Test("a pause is heard as a stop in place of a comma, with its silence, and keeps a stop already there")
    func pauses() throws {
        let heard = dictation(["If it fails, {/} we stop. {/} then we look."]).heard
        #expect(heard.map(\.text) == ["If it fails. We stop. Then we look."])
        let words = heard.flatMap(\.segments).flatMap(\.words)
        let silence = try #require(words[3].start) - (try #require(words[2].end))
        #expect(silence > .seconds(PauseLength.usual.sentencePause))
        #expect(words[1].start == words[0].end)
    }

    @Test("a long dictation is cut at the longest silence of a comfortably long window, and loses no word")
    func windows() {
        let sentence = Array(repeating: "word", count: 19).joined(separator: " ") + " end."
        let paused = Array(repeating: "word", count: 5).joined(separator: " ") + " {/} go on."
        let heard = dictation([
            Array(repeating: sentence, count: 2).joined(separator: " ") + " " + paused + " " + sentence
        ]).heard
        #expect(heard.count == 2)
        #expect(heard[0].text.hasSuffix("word."))
        #expect(heard[1].text.hasPrefix("Go on."))
        #expect(heard[0].trailingSilence == heard[1].leadingSilence)
        #expect(heard[0].trailingSilence > .zero)
        #expect(dictation([]).heard.isEmpty)
        let endless = dictation([Array(repeating: "word", count: 200).joined(separator: " ")]).heard
        #expect(endless.count == 3)
        #expect(endless.flatMap(\.segments).flatMap(\.words).count == 200)
        #expect(
            HeardTranscript([["one", "two", "three"]]).windows(
                under: SpeechWindowing(comfortableLength: 0.1, maximumLength: 0.2)
            ).count == 1)
    }

    @Test("a passage's meant text survives being stored, and an older record without one still reads")
    func stored() throws {
        let passage = dictation(["{We|Um, we} wait."]).passage
        let data = try JSONEncoder().encode(passage)
        #expect(try JSONDecoder().decode(TranscriptionCase.self, from: data) == passage)
        let old = #"{"id":"a","language":"english","stressor":"everyday","romanised":"Hi."}"#
        #expect(try JSONDecoder().decode(TranscriptionCase.self, from: Data(old.utf8)).written == nil)
    }
}
