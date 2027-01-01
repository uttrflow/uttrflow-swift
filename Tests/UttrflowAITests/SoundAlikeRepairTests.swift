import Synchronization
import Testing

@testable import UttrflowAI
@testable import UttrflowCore

/// The repair of sound-alikes over a scripted reading of each sentence.
@Suite("SoundAlikeRepair")
struct SoundAlikeRepairTests {
    /// Holds one word as the user wrote it, and offers nothing.
    private struct Vouching: CandidateSource {
        let word: String
        func candidates(for word: Draft.Word, in situation: Situation) async -> [Reading] { [] }
        func vouches(for heard: String, in situation: Situation) async -> Bool { heard == word }
    }

    /// A repair whose model scores each line by the likely words in it, ten apiece.
    private func repair(
        preferring likely: String..., by gain: Double = 10, sources: [any CandidateSource] = []
    ) -> SoundAlikeRepair {
        SoundAlikeRepair(
            tuning: TidyTuning(lead: 3) { lines in
                lines.map { line in
                    Double(WordTokens.words(line, .display).count { likely.contains(WordShape($0).key) })
                        * gain
                }
            }, sources: sources)
    }

    private func request(
        _ transcription: Transcription, to destination: Destination = .document
    ) -> TransformationRequest {
        let app = AppContext(documentName: "Notes")
        return TransformationRequest(
            transcription: transcription, context: app,
            situation: Situation(app: app, insertion: app.insertionPoint, destination: destination))
    }

    private func written(
        _ text: String, by repair: SoundAlikeRepair, to destination: Destination = .document
    ) async -> String {
        await repair.repaired(request(Transcription(text: text), to: destination)).request.transcription.text
    }

    @Test(
        "writes the sound-alike the sentence is likelier with, its marks and capital kept",
        arguments: [
            ("we ship next weak, i think", "week", "we ship next week, i think"),
            ("Their is a problem.", "there", "There is a problem."),
            ("your late again", "you're", "you're late again"),
            ("the kids (there kids) left", "their", "the kids (their kids) left"),
        ])
    func repairs(heard: String, likely: String, expected: String) async {
        #expect(await written(heard, by: repair(preferring: likely)) == expected)
    }

    @Test("a lead short of the measured one leaves the word as heard")
    func shortLeadChangesNothing() async {
        let heard = "we ship next weak"
        #expect(await written(heard, by: repair(preferring: "week", by: 2.9)) == heard)
        #expect(await written(heard, by: repair(preferring: "week", by: 3)) == "we ship next week")
    }

    @Test("each sentence is read alone, so one far away cannot decide a word")
    func sentencesAreReadAlone() async {
        let lines = Mutex<[String]>([])
        let repair = SoundAlikeRepair(
            tuning: TidyTuning(lead: 3) { asked in
                lines.withLock { $0 = asked }
                return asked.map { _ in 0 }
            }, sources: [])
        _ = await repair.repaired(request(Transcription(text: "it is dark. next weak we go")))
        #expect(lines.withLock(\.self).first == "Next weak we go.")
        #expect(!lines.withLock(\.self).contains { $0.contains("dark") })
    }

    @Test("a long run with no stops is read in lines of at most thirty words")
    func longRunsAreCut() {
        let ranges = SoundAlikeRepair.sentences(in: [String](repeating: "word", count: 65))
        #expect(ranges == [0..<30, 30..<60, 60..<65])
        #expect(SoundAlikeRepair.sentences(in: []).isEmpty)
    }

    @Test("a word the screen or the dictionary holds as heard is never argued away by its sentence")
    func vouchedWordStands() async {
        let vouched = repair(preferring: "cache", sources: [Vouching(word: "cash")])
        #expect(await written("clear the cash today", by: vouched) == "clear the cash today")
        let shown = AppContext(documentName: "Petty cash")
        let onScreen = TransformationRequest(
            transcription: Transcription(text: "clear the cash today"), context: shown,
            situation: Situation(app: shown, insertion: shown.insertionPoint, destination: .document))
        let reading = repair(preferring: "cache", sources: [ScreenCandidates()])
        #expect(await reading.repaired(onScreen).request == onScreen)
        #expect(await written("clear the cash today", by: reading) == "clear the cache today")
    }

    @Test("a settled word and a name keep their spelling")
    func settledWordsAndNamesStand() async {
        let settled = Transcription(
            text: "next weak",
            segments: [
                TranscriptionSegment(
                    text: "next weak", start: .zero, end: .seconds(1),
                    words: [
                        TranscribedWord(text: "next", confidence: 0.9),
                        TranscribedWord(text: "weak", confidence: 0.9, settled: true),
                    ])
            ])
        let likely = repair(preferring: "week")
        #expect(await likely.repaired(request(settled)).request.transcription == settled)
        #expect(await written("I met John today", by: repair(preferring: "jon")) == "I met John today")
    }

    @Test("the other words keep their scores and times, and so does the one rewritten")
    func evidenceIsKept() async {
        let heard = Transcription(
            text: "next  weak",
            segments: [
                TranscriptionSegment(
                    text: "next weak", start: .zero, end: .seconds(2),
                    words: [
                        TranscribedWord(text: "next", confidence: 0.4, start: .zero, end: .seconds(1)),
                        TranscribedWord(text: "weak", confidence: 0.7, start: .seconds(1), end: .seconds(2)),
                    ])
            ], audioDuration: .seconds(2))
        let result = await repair(preferring: "week").repaired(request(heard))
        let words = result.request.transcription.segments.flatMap(\.words)
        #expect(result.request.transcription.text == "next  week")
        #expect(words.map(\.text) == ["next", "week"])
        #expect(words.map(\.confidence) == [0.4, 0.7])
        #expect(words.map(\.end) == [.seconds(1), .seconds(2)])
        #expect(result.rewrites == [.init(from: "weak", to: "week")])
    }

    @Test("words with no score stay without one")
    func unscoredStaysUnscored() async {
        let result = await repair(preferring: "week").repaired(request(Transcription(text: "next weak")))
        #expect(result.request.transcription.segments.isEmpty)
        #expect(result.request.transcription.text == "next week")
    }

    @Test(
        "reads English prose only",
        arguments: [
            ("next weak", Destination.codeEditor), ("next weak", .terminal), ("next weak", .sqlEditor),
            ("kal nahi weak hai", .document), ("caf\u{E9} next weak", .document),
        ])
    func otherTextIsLeftAlone(heard: String, destination: Destination) async {
        #expect(await written(heard, by: repair(preferring: "week"), to: destination) == heard)
    }

    @Test("a model that cannot answer changes nothing")
    func noScoresChangeNothing() async {
        let silent = SoundAlikeRepair(tuning: TidyTuning(lead: 3) { _ in [] }, sources: [])
        #expect(await written("next weak", by: silent) == "next weak")
    }

    @Test(
        "number words, hesitations, regional spellings and unknown words have no other spelling",
        arguments: ["two", "four", "eight", "um", "grey", "metre", "tyres", "zzqx", "--"])
    func nothingToOffer(word: String) {
        #expect(SoundAlikes.spellings(for: word).isEmpty)
    }

    @Test("every contraction and the words said like it are offered for each other")
    func contractionsArePaired() {
        #expect(Set(SoundAlikes.spellings(for: "there")).isSuperset(of: ["their", "they're"]))
        #expect(SoundAlikes.spellings(for: "It\u{2019}s,") == ["Its,"])
        #expect(SoundAlikes.spellings(for: "its") == ["it's"])
    }
}
