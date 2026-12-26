import Foundation
import Testing

@testable import UttrflowCore
@testable import UttrflowPipeline
@testable import UttrflowTestSupport

// MARK: - Doubles

/// A recogniser that reads out a scripted line per call and hears nothing once they run out.
private func reading(_ lines: [String]) -> FakeSpeechEngine {
    let heard = lines.map {
        Transcription(text: $0, detectedLanguage: DetectedLanguage(code: .english, confidence: 1))
    }
    return FakeSpeechEngine(transcribing: .successes(heard, afterwards: .failure(.nothingHeard)))
}

/// A dictionary that writes one word the way the user spells it wherever the recogniser heard it.
private struct Respelling: WordCorrecting {
    let heard: String
    let wrote: String

    func corrections(
        for transcription: Transcription, seeing context: AppContext
    ) async throws(DictationChangeError) -> [DictationCorrection] {
        let words = transcription.text.split(whereSeparator: \.isWhitespace).map(String.init)
        guard let index = words.firstIndex(of: heard) else { return [] }
        return [
            DictationCorrection(
                heard: heard, wrote: wrote, wordRange: index..<(index + 1), entryID: UUID(),
                reason: .seenOnScreen, heardConfidence: 0.2)
        ]
    }
}

/// A tidier that finishes each piece the way the real one does — a capital at the front, a full stop at the end.
private func finishing() -> FakeTranscriptCleaner {
    FakeTranscriptCleaner(
        tidying: { WordShape.finished(WordShape.capitalised($0)) }, producedBy: .foundationModels)
}

/// A recording with a clear pause between each of its three phrases.
private enum Take {
    static let rate = AudioSamples.canonicalSampleRate

    static func tone(_ seconds: Double) -> [Float] {
        (0..<Int(seconds * Double(rate))).map { 0.3 * Float(sin(Double($0) * 0.07)) }
    }

    static func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * Double(rate)))
    }

    static let threePieces = AudioSamples.canonical(
        tone(1.2) + silence(0.5) + tone(1.2) + silence(0.5) + tone(1.2))
}

/// Windows short enough for a test recording to have several.
private let quick = SpeechWindowing(comfortableLength: 1, maximumLength: 2.2, minimumSpeech: 0.2)

extension DictationState {
    fileprivate var inserted: String? {
        if case .inserted(let outcome) = self { outcome.text } else { nil }
    }
}

// MARK: - Tests

@Suite("Dictation pipeline: laying out the pieces it joins")
struct DictationPipelineJoinTests {
    /// Runs one whole dictation of three pieces against the screen `context` shows, answering what was inserted.
    private func dictate(_ lines: [String], seeing context: AppContext) async -> String? {
        let capture = FakeAudioCaptureEngine(stopOutcome: .success(Take.threePieces))
        let inserter = FakeTextInserter()
        let pipeline = DictationPipeline(
            capture: capture, speech: reading(lines), cleaner: finishing(),
            context: FakeContextEngine(context: context), inserter: inserter, windowing: quick)

        await pipeline.startRecording()
        await pipeline.finishRecording()
        return await pipeline.currentState.inserted
    }

    private static let document = AppContext.fixture(
        applicationName: "TextEdit", bundleIdentifier: "com.apple.TextEdit", documentName: "Notes")
    private static let sheet = AppContext.fixture(
        applicationName: "Numbers", bundleIdentifier: "com.apple.iWork.Numbers", documentName: "Sheet 1")
    private static let mail = AppContext.fixture(
        applicationName: "Mail", bundleIdentifier: "com.apple.mail", documentName: "Draft")

    /// What the recogniser was told came before each window, and the texts tidied, for one recording run as `run` says.
    private func inputs(
        _ lines: [String], run: (DictationPipeline) async -> Void,
        capture: FakeAudioCaptureEngine = FakeAudioCaptureEngine(),
        recordings: FakeRecordingKeeper = FakeRecordingKeeper()
    ) async -> (recogniser: [String?], tidied: [String]) {
        let speech = reading(lines)
        let cleaner = finishing()
        let pipeline = DictationPipeline(
            capture: capture, speech: speech, cleaner: cleaner,
            context: FakeContextEngine(context: Self.document), inserter: FakeTextInserter(),
            corrector: Respelling(heard: "bild", wrote: "build"), recordings: recordings, windowing: quick)
        await run(pipeline)
        let decoded = await speech.transcribeCalls.events.prefix(lines.count).map(\.options.precedingText)
        return (
            Array(decoded), cleaner.requests.filter { $0.scope == .piece }.map(\.transcription.text)
        )
    }

    @Test(
        "each window is decoded after the one before it as corrected, and all are tidied as one text, whether released or retried"
    )
    func inputsAreTheSameOnEveryPath() async {
        let lines = ["we waited for the bild", "because the runner was slow", "and then it passed"]
        let corrected = "we waited for the build"
        let recogniser: [String?] = [nil, corrected, lines[1]]
        let released = FakeAudioCaptureEngine(stopOutcome: .success(Take.threePieces))
        let recording = KeptRecording(id: UUID(), when: Date(), duration: .seconds(5))
        let kept = FakeRecordingKeeper(waiting: [recording], audioOutcome: .success(Take.threePieces))
        let dictate: (DictationPipeline) async -> Void = {
            await $0.startRecording()
            await $0.finishRecording()
        }

        let release = await inputs(lines, run: dictate, capture: released)
        let retry = await inputs(lines, run: { await $0.retry(recording.id) }, recordings: kept)

        for path in [release, retry] {
            #expect(path.recogniser == recogniser)
            #expect(path.tidied == [([corrected] + lines[1...]).joined(separator: " ")])
        }
    }

    @Test(
        "a piece that repeats a long run of the context before it is not passed forward, on every path",
        .bug(id: 4163)
    )
    func echoedPieceIsNotConditioningForTheNext() async {
        let echoed = "we waited for the build to finish before the release"
        let lines = [echoed, echoed + " again", "and then it passed"]
        // The second piece repeats the first's words, so the third is decoded after the caret read alone.
        let recogniser: [String?] = [nil, echoed, nil]
        let released = FakeAudioCaptureEngine(stopOutcome: .success(Take.threePieces))
        let recording = KeptRecording(id: UUID(), when: Date(), duration: .seconds(5))
        let kept = FakeRecordingKeeper(waiting: [recording], audioOutcome: .success(Take.threePieces))
        let dictate: (DictationPipeline) async -> Void = {
            await $0.startRecording()
            await $0.finishRecording()
        }

        let release = await inputs(lines, run: dictate, capture: released)
        let retry = await inputs(
            lines, run: { await $0.retry(recording.id) }, recordings: kept)

        for path in [release, retry] {
            #expect(path.recogniser == recogniser)
        }
    }

    @Test("a spoken sequence over three pieces of a real dictation becomes a list in a document")
    func listInADocument() async {
        let text = await dictate(
            ["first we fix the build", "second we review the PR", "third we ship it"],
            seeing: Self.document)
        #expect(text == "- We fix the build\n- We review the PR\n- We ship it")
    }

    @Test("the same dictation into a chat window stays prose, on the one line Return would send")
    func listInAChatStaysProse() async {
        let text = await dictate(
            ["first we fix the build", "second we review the PR", "third we ship it"],
            seeing: .fixture())
        #expect(text == "First we fix the build second we review the PR third we ship it.")
    }

    @Test("a topic word after a pause opens a paragraph in an email")
    func topicWordInAnEmail() async {
        let text = await dictate(
            ["thanks for the update.", "Also the deck is ready.", "The build is green"], seeing: Self.mail)
        #expect(text == "Thanks for the update.\n\nAlso the deck is ready. The build is green.")
    }

    @Test("a cell never gets a line break, whatever the speaker opened a piece with")
    func spreadsheetStaysOnOneLine() async {
        let text = await dictate(
            ["first we fix the build", "second we review the PR", "also the deck is ready"],
            seeing: Self.sheet)
        #expect(
            text == "First we fix the build second we review the PR also the deck is ready.")
    }

    @Test("a correction the speaker made across a pause takes the words it replaced with it")
    func restatementAcrossAPause() async {
        let text = await dictate(
            ["let's meet at four", "no sorry at five", "in the small room"], seeing: Self.document)
        #expect(text == "Let's meet at five in the small room.")
    }
}
