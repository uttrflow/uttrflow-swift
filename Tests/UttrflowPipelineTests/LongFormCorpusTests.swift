import Foundation
import Synchronization
import Testing
import UttrflowCore

@testable import UttrflowAI
@testable import UttrflowPipeline
@testable import UttrflowTestSupport

/// What the scripted model does with one part of a text: answer it, never answer, or answer with something the guard refuses.
enum PartOutcome: Sendable {
    case answers
    case hangs
    case refused
}

/// A model engine that finishes each part it is given, except the ones holding a word it is told to fail on.
private final class ScriptedPartModel: TextTransformationEngine {
    let kind = TransformerKind.foundationModels
    /// The outcome of any part holding the word.
    let failing: [String: PartOutcome]
    let asked = Mutex<[String]>([])
    /// Whether a part is waiting for an answer that never comes.
    let hanging = Mutex(false)

    init(failing: [String: PartOutcome] = [:]) { self.failing = failing }

    func availability(for request: TransformationRequest) async -> TransformerAvailability { .available }

    func transform(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> TransformationResult {
        let text = request.transcription.text
        asked.withLock { $0.append(text) }
        let words = Set(WordTokens.words(text, .comparison).map { $0.lowercased() })
        switch failing.first(where: { words.contains($0.key) })?.value ?? .answers {
        case .answers:
            // The marks a model writes, told apart from the rules' by the dash.
            return TransformationResult(
                text: text.replacingOccurrences(of: " because ", with: " \u{2013} because "), producedBy: kind
            )
        case .hangs:
            hanging.withLock { $0 = true }
            try? await Task.sleep(for: .seconds(3600))
            throw .cancelled
        case .refused:
            throw .outputRejected(reason: "changed the meaning", kind: .lostWord)
        }
    }
}

@Suite(
    "Long-form corpus: a dictation of several minutes, tidied as one text in parts",
    .timeLimit(.minutes(1)))
struct LongFormCorpusTests {
    private static let document = AppContext.fixture(
        applicationName: "TextEdit", bundleIdentifier: "com.apple.TextEdit", documentName: "Notes")

    /// Invented sentences; each round of them is numbered, so no two parts read alike.
    private static let sentences = [
        "The import job reads the queue in large batches.",
        "It stops early because the worker holds the lock.",
        "We moved the retry limit into the settings file.",
        "The dashboard shows the count for each region.",
        "Nobody has checked the older clients against it.",
        "The schema change needs a second reviewer before it lands.",
    ]

    /// About `words` words in windows of two sentences, with a long pause before each new subject.
    private static func windows(words: Int) -> [Transcription] {
        var heard: [Transcription] = []
        var count = 0
        var round = 0
        while count < words {
            for pair in stride(from: 0, to: sentences.count, by: 2) {
                let text = "Point\(round)x\(pair) is done. " + sentences[pair] + " " + sentences[pair + 1]
                count += text.spokenWordCount
                heard.append(
                    Transcription(
                        text: text, detectedLanguage: DetectedLanguage(code: .english, confidence: 1),
                        trailingSilence: .seconds(pair == 4 ? 3 : 1)))
            }
            round += 1
        }
        return heard
    }

    private static func pipeline(
        _ cleaner: any TranscriptCleaning, clock: ManualClock = ManualClock()
    )
        -> DictationPipeline
    {
        DictationPipeline(
            capture: FakeAudioCaptureEngine(), speech: FakeSpeechEngine(), cleaner: cleaner,
            context: FakeContextEngine(), inserter: FakeTextInserter(), clock: clock)
    }

    private static func words(_ text: String) -> [String] {
        WordTokens.words(text, .comparison).map { $0.lowercased() }
    }

    @Test("a 2,000-word dictation keeps every word in order, has paragraphs, and is tidied to its end")
    func twoThousandWords() async throws {
        let heard = Self.windows(words: 2_000)
        let model = ScriptedPartModel()
        let router = TransformerRouter(
            engines: [model, RuleBasedTransformer()], preference: [.foundationModels, .rules],
            clock: ManualClock())
        let trace = await Self.pipeline(router).trace(heard, seeing: Self.document)
        let text = try #require(trace.text)
        let parts = try #require(trace.joined).parts

        #expect(Self.words(text) == Self.words(heard.map(\.text).joined(separator: " ")))
        #expect(text.components(separatedBy: "\n\n").count > 5)
        #expect(parts.count >= 2_000 / TextParts.longest)
        #expect(parts.allSatisfy { $0.cleaned.producedBy == .foundationModels })
        #expect(model.asked.withLock { $0 } == parts.map(\.heard.text))
        // Tidied throughout: every "because" the model marks is marked, in the last part as in the first.
        #expect(!text.contains("early because"))
    }

    @Test(
        "a part the model refuses or never answers falls back alone",
        arguments: [PartOutcome.refused, .hangs])
    func onePartFallsBackAlone(outcome: PartOutcome) async throws {
        let heard = Self.windows(words: 600)
        let clock = ManualClock()
        let model = ScriptedPartModel(failing: ["point3x0": outcome])
        let router = TransformerRouter(
            engines: [model, RuleBasedTransformer()],
            preference: [.foundationModels, .rules], clock: clock)
        let running = Task {
            await Self.pipeline(router, clock: clock).trace(heard, seeing: Self.document)
        }
        if case .hangs = outcome {
            // Every part arms the engine's limit, so the clock moves only once the failing part is the one waiting.
            try await eventually { model.hanging.withLock { $0 } }
            await clock.advanceWhenSomethingIsWaiting(by: StageTimeout.engine)
        }
        let trace = await running.value
        let joined = try #require(trace.joined)

        let fallen = joined.parts.filter { $0.cleaned.producedBy != .foundationModels }
        #expect(joined.parts.count > 3)
        #expect(fallen.count == 1)
        #expect(fallen.first?.cleaned.producedBy == .rules)
        #expect(fallen.first?.heard.text.contains("Point3x0") == true)
        #expect(joined.laid.cleaned.producedBy == .rules, "one part the rules wrote makes the whole theirs")
        #expect(
            Self.words(try #require(trace.text)) == Self.words(heard.map(\.text).joined(separator: " ")))
    }

    @Test(
        "each part is tidied after the words of the part before it, and the entries every part took are kept")
    func partsCarryTheWordsBefore() async throws {
        let entry = UUID()
        let cleaner = FakeTranscriptCleaner(taking: [entry])
        let trace = await Self.pipeline(cleaner).trace(Self.windows(words: 400), seeing: Self.document)
        let parts = try #require(trace.joined).parts.map(\.heard.text)
        let asked = cleaner.requests.filter { $0.scope == .piece }

        #expect(parts.count > 2)
        #expect(asked.map(\.transcription.text) == parts)
        #expect(asked.map(\.precedingPiece) == [nil] + parts.dropLast().map(Optional.some))
        #expect(trace.joined?.laid.cleaned.entriesTaken == parts.map { _ in entry })
    }
}
