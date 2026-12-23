import Foundation
import Testing

@testable import UttrflowAI
@testable import UttrflowCore
@testable import UttrflowDictionary
@testable import UttrflowPipeline
@testable import UttrflowTestSupport

@Suite("Cleaning recognised pieces without recording")
struct CleanedDictationTests {
    private static let entry = DictionaryEntry(
        word: "Uttrflow", pronunciation: "utter flow", origin: .added, firstSeen: .distantPast)

    private func pipeline(
        knowing entries: [DictionaryEntry] = [], layers: QualityLayers = QualityLayers(),
        speechWords: @escaping @Sendable (AppContext) async -> [String] = { _ in [] }
    ) -> DictationPipeline {
        let index = PhoneticIndex(entries: entries)
        let router = TransformerRouter(
            engines: [RuleBasedTransformer()], preference: [.rules], clock: ManualClock(),
            rulesAlone: .shortReplies)
        return DictationPipeline(
            capture: FakeAudioCaptureEngine(), speech: FakeSpeechEngine(), cleaner: router,
            context: FakeContextEngine(), inserter: FakeTextInserter(), speechWords: speechWords,
            corrector: DictionaryCorrections { _ in index }, layers: layers)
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

    @Test("each piece is reported as tidied, and the joined text is what one dictation of them writes")
    func piecesAndWhole() async {
        let cleaned = await pipeline().clean(
            [Transcription(text: "four hundred"), Transcription(text: "and twenty dollars")],
            seeing: AppContext())

        #expect(cleaned.pieces == ["400", "and 20 dollars"])
        let whole = await pipeline().clean(
            [Transcription(text: "four hundred and twenty dollars")], seeing: AppContext())
        #expect(cleaned.text == whole.text)
    }

    @Test("a model reads the joined pieces once, without their pause stops, and places the sentence ends")
    func modelReadsWholeMessage() async {
        let model = WholeReadingModel(answer: "The whole thing we created, Uttrflow, is not good enough.")
        let router = TransformerRouter(
            engines: [model, RuleBasedTransformer()], preference: [.localModel, .rules], clock: ManualClock())
        let pipeline = DictationPipeline(
            capture: FakeAudioCaptureEngine(), speech: FakeSpeechEngine(), cleaner: router,
            context: FakeContextEngine(), inserter: FakeTextInserter())

        let cleaned = await pipeline.clean(
            [
                Transcription(text: "The whole thing we created."),
                Transcription(text: "Uttrflow is not good enough."),
            ],
            seeing: AppContext())

        let read = await model.wholeReads.events.map(\.transcription.text)
        #expect(read == ["The whole thing we created Uttrflow is not good enough."])
        #expect(cleaned.text == "The whole thing we created, Uttrflow, is not good enough.")
    }

    @Test("a dictionary word split by a pause is corrected across the seam")
    func dictionaryAcrossSeam() async {
        let cleaned = await pipeline(knowing: [Self.entry]).clean(
            [
                scored("Uttrflow works offline and the whole point of ?utter"),
                scored("?flow is that nothing leaves the Mac"),
            ], seeing: AppContext())

        #expect(cleaned.text?.contains("point of Uttrflow is") == true)
        #expect(cleaned.pieces.allSatisfy { !$0.contains("of Uttrflow") })
    }

    @Test("the dictionary corrects a doubted run and leaves an unscored transcript alone")
    func dictionaryNeedsScores() async {
        let corrector = DictionaryCorrections { _ in PhoneticIndex(entries: [Self.entry]) }

        let said = "Uttrflow works offline and the whole point of ?utter ?flow is that nothing leaves the Mac"
        let heard = await corrector.corrections(for: scored(said), seeing: AppContext())
        let unscored = await corrector.corrections(
            for: Transcription(text: said.replacingOccurrences(of: "?", with: "")), seeing: AppContext())

        #expect(heard.map(\.wrote) == ["Uttrflow"])
        #expect(unscored.isEmpty)
    }

    @Test("an unscored transcript still takes an entry's case, which weighs nothing")
    func unscoredTakesTheEntryCase() async {
        let corrector = DictionaryCorrections { _ in PhoneticIndex(entries: [Self.entry]) }
        let unscored = await corrector.corrections(
            for: Transcription(text: "the uttrflow build is green"), seeing: AppContext())

        #expect(unscored.map(\.wrote) == ["Uttrflow"])
        #expect(unscored.map(\.reason) == [.spelledAsInDictionary])
    }

    @Test("formatting switched off leaves each piece as heard and corrected")
    func formattingOff() async {
        let off = QualityLayers(enabled: QualityLayers().enabled.subtracting([.formatting]))
        let cleaned = await pipeline(layers: off).clean(
            [Transcription(text: "four hundred"), Transcription(text: "and twenty dollars")],
            seeing: AppContext())

        #expect(cleaned.pieces == ["four hundred", "and twenty dollars"])
        #expect(await pipeline(layers: off).arrival(ofSpoken: "four hundred") == "four hundred")
    }

    @Test(
        "each correcting layer switched off stops the dictionary moving a word",
        arguments: [QualityLayer.evidenceCapture, .candidateGeneration, .scoring, .overrideGate])
    func correctingLayerOff(_ layer: QualityLayer) async {
        let said = [scored("Uttrflow works offline and the point of ?utter ?flow is that nothing leaves")]
        let without = QualityLayers(enabled: QualityLayers().enabled.subtracting([layer]))
        let on = await pipeline(knowing: [Self.entry]).clean(said, seeing: AppContext())
        let off = await pipeline(knowing: [Self.entry], layers: without).clean(said, seeing: AppContext())

        #expect(on.text?.contains("point of Uttrflow is") == true)
        #expect(off.text?.contains("point of utter flow is") == true)
    }

    @Test("the tidier is given the dictation's words, so a lower-case entry keeps its case at the start")
    func tidierGetsTheDictationWords() async {
        let cleaned = await pipeline(speechWords: { _ in ["qelvo"] }).clean(
            [Transcription(text: "qelvo apply the manifest")], seeing: AppContext())

        #expect(cleaned.text?.hasPrefix("qelvo apply") == true)
    }

    @Test("nothing writable is reported as no text, as a dictation refuses silence")
    func nothingWritable() async {
        let cleaned = await pipeline().clean([Transcription(text: "...")], seeing: AppContext())

        #expect(cleaned.text == nil)
    }
}

/// A model that keeps each piece as heard and answers the whole message with a set reading.
private actor WholeReadingModel: TextTransformationEngine {
    nonisolated let kind = TransformerKind.localModel
    let wholeReads = CallLog<TransformationRequest>()
    private let answer: String

    init(answer: String) { self.answer = answer }

    func availability(for request: TransformationRequest) async -> TransformerAvailability { .available }

    func transform(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> TransformationResult {
        guard request.scope == .message else {
            return TransformationResult(text: request.transcription.text, producedBy: kind)
        }
        await wholeReads.append(request)
        return TransformationResult(text: answer, producedBy: kind)
    }
}
