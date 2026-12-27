import Testing
import UttrflowCore
import UttrflowTestSupport

@testable import UttrflowAI
@testable import UttrflowPipeline

/// One dictation spoken over several pieces, each as the recogniser stopped it, and the message it must become.
struct MultiPieceCase: Sendable, CustomTestStringConvertible {
    let id: String
    let pieces: [String]
    let context: AppContext
    let destination: Destination
    let expected: String

    var testDescription: String { id }
}

@Suite("Multi-piece corpus: whole-message decisions are made once, of the joined text")
struct MultiPieceCorpusTests {
    private let router = TransformerRouter(
        engines: [RuleBasedTransformer()], preference: [.rules], clock: ManualClock())

    private static let chat = AppContext.fixture(
        applicationName: "Messages", bundleIdentifier: "com.apple.MobileSMS")
    private static let document = AppContext.fixture(
        applicationName: "TextEdit", bundleIdentifier: "com.apple.TextEdit", documentName: "Notes")
    private static let midSentence = AppContext.fixture(
        applicationName: "TextEdit", bundleIdentifier: "com.apple.TextEdit", documentName: "Notes",
        precedingText: "The report says that ")

    static let cases: [MultiPieceCase] = [
        MultiPieceCase(
            id: "chat-two-pieces-short-message-no-stop", pieces: ["on my way.", "be there soon."],
            context: chat, destination: .messaging, expected: "On my way. Be there soon"),
        MultiPieceCase(
            id: "chat-three-pieces-long-message-takes-stop",
            pieces: ["i left the office.", "the traffic is bad.", "i will be late"],
            context: chat, destination: .messaging,
            expected: "I left the office. The traffic is bad. I will be late."),
        MultiPieceCase(
            id: "document-two-pieces-one-final-stop", pieces: ["the build failed", "on the release branch."],
            context: document, destination: .document, expected: "The build failed on the release branch."),
        MultiPieceCase(
            id: "mid-sentence-caret-lowers-only-the-first-piece",
            pieces: ["the deployment timed out.", "we restarted it."],
            context: midSentence, destination: .document,
            expected: "the deployment timed out. We restarted it."),
        MultiPieceCase(
            id: "plain-bullet-inside-the-first-piece-is-laid-out-with-the-bullets-after-it",
            pieces: ["the list is bullet point milk", "bullet point eggs", "bullet point bread"],
            context: AppContext(), destination: .plain, expected: "The list is\n- Milk\n- Eggs\n- Bread"),
        MultiPieceCase(
            id: "plain-bullet-pieces-keep-the-stops-the-one-piece-form-keeps",
            pieces: ["Agenda.", "Bullet point budget.", "Bullet point hiring.", "Bullet point roadmap."],
            context: AppContext(), destination: .plain,
            expected: "Agenda.\n- Budget.\n- Hiring.\n- Roadmap"),
    ]

    @Test(
        "a bullet list said with pauses is written as the same words said in one piece",
        arguments: cases.filter { $0.destination == .plain })
    func bulletListAsOnePiece(_ testCase: MultiPieceCase) async {
        let whole = MultiPieceCase(
            id: testCase.id, pieces: [testCase.pieces.joined(separator: " ")], context: testCase.context,
            destination: testCase.destination, expected: testCase.expected)
        #expect(await dictate(testCase) == dictate(whole))
    }

    @Test("each case comes out as the whole message it is", arguments: cases)
    func joinedMessage(_ testCase: MultiPieceCase) async {
        #expect(await dictate(testCase) == testCase.expected)
    }

    /// Writes the pieces as a dictation of them does.
    private func dictate(_ testCase: MultiPieceCase) async -> String? {
        let pipeline = DictationPipeline(
            capture: FakeAudioCaptureEngine(), speech: FakeSpeechEngine(), cleaner: router,
            context: FakeContextEngine(), inserter: FakeTextInserter())
        let heard = testCase.pieces.map {
            Transcription(text: $0, detectedLanguage: DetectedLanguage(code: .english, confidence: 1))
        }
        return await pipeline.clean(heard, seeing: testCase.context).text
    }
}
