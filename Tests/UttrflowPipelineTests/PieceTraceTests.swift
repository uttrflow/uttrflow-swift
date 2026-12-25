import Foundation
import Testing

@testable import UttrflowAI
@testable import UttrflowCore
@testable import UttrflowDictionary
@testable import UttrflowPipeline
@testable import UttrflowTestSupport

@Suite("Tracing a dictation's pieces and the text they are tidied as")
struct PieceTraceTests {
    private static let entry = DictionaryEntry(
        word: "Uttrflow", pronunciation: "utter flow", origin: .added, firstSeen: .distantPast)

    private func pipeline(knowing entries: [DictionaryEntry] = []) -> DictationPipeline {
        let index = PhoneticIndex(entries: entries)
        return DictationPipeline(
            capture: FakeAudioCaptureEngine(), speech: FakeSpeechEngine(),
            cleaner: TransformerRouter(
                engines: [RuleBasedTransformer()], preference: [.rules], clock: ManualClock()),
            context: FakeContextEngine(), inserter: FakeTextInserter(),
            corrector: DictionaryCorrections { _ in index })
    }

    /// A transcript scored word by word, a word marked `?` doubted at the confidence the recogniser gives a guess.
    private func scored(_ marked: String) -> Transcription {
        let words = marked.split(separator: " ").map {
            TranscribedWord(
                text: $0.replacingOccurrences(of: "?", with: ""), confidence: $0.hasPrefix("?") ? 0.2 : 1)
        }
        let text = words.map(\.text).joined(separator: " ")
        return Transcription(
            text: text, segments: [TranscriptionSegment(text: text, start: .zero, end: .zero, words: words)])
    }

    @Test(
        "a replayed cut shows each piece as heard, then the one text they are tidied as, with no stop at the cut"
    )
    func cutIsNoStop() async {
        let pieces = [Transcription(text: "the team"), Transcription(text: "actually shipped the release")]
        let trace = await pipeline().trace(pieces, seeing: AppContext())
        let whole = await pipeline().clean(
            [Transcription(text: "the team actually shipped the release")], seeing: AppContext())

        #expect(
            trace.lines == [
                "piece 1    the team", "piece 2    actually shipped the release",
                "whole      the team actually shipped the release", "tidied by  rules",
                "tidied     the team actually shipped the release",
                "laid out   the team actually shipped the release",
                "message    The team actually shipped the release.",
                "result     The team actually shipped the release.",
            ])
        #expect(trace.text == (await pipeline().clean(pieces, seeing: AppContext())).text)
        #expect(trace.text == whole.text)
    }

    @Test("a number cut by a pause is tidied whole")
    func numberAcrossACut() async {
        let trace = await pipeline().trace(
            [Transcription(text: "four hundred"), Transcription(text: "and twenty dollars")],
            seeing: AppContext())

        #expect(trace.lines.contains("whole      four hundred and twenty dollars"))
        #expect(trace.lines.contains("tidied     420 dollars"))
    }

    @Test("a dictionary word split by a pause is shown corrected in the whole, before it is tidied")
    func correctedAtSeam() async {
        let trace = await pipeline(knowing: [Self.entry]).trace(
            [
                scored("Uttrflow works offline and the whole point of ?utter"),
                scored("?flow is that nothing leaves the Mac"),
            ], seeing: AppContext())

        #expect(trace.lines.first { $0.hasPrefix("whole") }?.contains("point of Uttrflow is") == true)
        #expect(trace.pieces.allSatisfy { !$0.corrected.text.contains("of Uttrflow") })
    }

    @Test("a word the dictionary moves inside a piece is shown before that piece is tidied")
    func correctedInPiece() async {
        let trace = await pipeline(knowing: [Self.entry]).trace(
            [scored("Uttrflow works offline and the whole point of ?utter ?flow is privacy")],
            seeing: AppContext())

        #expect(
            trace.lines.contains(
                "dictionary Uttrflow works offline and the whole point of Uttrflow is privacy"))
    }

    @Test("nothing writable is traced as such, as a dictation refuses silence")
    func nothingWritable() async {
        let trace = await pipeline().trace([Transcription(text: "...")], seeing: AppContext())

        #expect(trace.text == nil)
        #expect(trace.lines.last == "result     nothing writable")
    }
}
