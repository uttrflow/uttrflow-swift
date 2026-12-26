// Tests that a run of the long dictations is scored, reported by voice, stored and compared as it should be.
import Foundation
import Testing
import UttrflowAI
import UttrflowAudio
import UttrflowCore
import UttrflowPipeline
import UttrflowTestSupport

@testable import UttrflowEval

@Suite("Long dictation runs")
struct LongDictationRunTests {
    private static let rules = TransformerRouter(
        engines: [RuleBasedTransformer()], preference: [.rules], clock: ManualClock())
    private let scorer = LongDictationScorer(cleaner: Self.rules) { _, _ in false }

    private func scored(
        _ id: String, _ text: String, against reference: String = "The cache is full. We wait.",
        cohort: String? = nil, failure: String? = nil
    ) -> ScoredDictation {
        ScoredDictation(
            id: id, cohort: cohort, text: text,
            score: FinalTextScore.measure(text, against: reference, terms: ["cache"]), failure: failure)
    }

    private func recording(_ passage: TranscriptionCase, cohort: String?) -> RecordedPassage {
        RecordedPassage(
            passage: passage, recordedAt: Date(timeIntervalSince1970: 0), durationSeconds: 1,
            sampleRate: 16_000,
            cohort: cohort.map { RecordingCohort(id: $0, speaker: "a", setting: "b") })
    }

    private func passage(
        _ read: String, written: String?, stressor: TranscriptionCase.Stressor = .technical
    )
        -> TranscriptionCase
    {
        TranscriptionCase(
            id: "p", language: .english, stressor: stressor, romanised: read, mustKeep: ["cache"],
            written: written)
    }

    @Test("a worse total and a context case lost are regressions, and a better run is none")
    func regressions() throws {
        let kept = MishearingVerdict(try contextCase("context-cache-cash"), text: "")
        #expect(!kept.passed)
        let good = LongDictationRun(cleaner: "rules", scored: [scored("a", "The cache is full. We wait.")])
        let bad = LongDictationRun(cleaner: "rules", scored: [scored("a", "The cash is. Full. We wait.")])
        #expect(good.regressions(from: bad).isEmpty)
        #expect(
            bad.regressions(from: good) == [
                "word errors 0 -> 1", "wrong terms 0 -> 1", "words that do not belong 0 -> 1",
                "false stops 0 -> 1", "sentences needing an edit 0 -> 1",
            ])
    }

    @Test("a real voice that gets worse is not hidden by a synthetic one that gets better")
    func voicesApart() {
        let (good, bad) = ("The cache is full. We wait.", "The cash is full. We wait.")
        let run = { (real: String, synthetic: String) in
            LongDictationRun(
                cleaner: "rules",
                scored: [
                    self.scored("a", real, cohort: "reader-1"),
                    self.scored("b", synthetic, cohort: "synthesised-voice"),
                ])
        }
        #expect(run(bad, good).regressions(from: run(good, bad)).first == "word errors 0 -> 1")
        #expect(
            run(good, bad).regressions(from: run(bad, good)).first == "synthetic voices: word errors 0 -> 1")
        let swapped = LongDictationRun(
            cleaner: "rules", scored: [scored("a", good), scored("b", good, cohort: "reader-1")])
        #expect(swapped.mismatch(with: run(good, good)) != nil)
    }

    @Test("a context case is judged on its word, not on exact wording")
    func context() throws {
        let testCase = try contextCase("context-cache-cash")
        let reworded = testCase.expected.replacingOccurrences(of: "at once", with: "at one")
        let passing = MishearingVerdict(testCase, text: reworded)
        #expect(passing.passed)
        #expect(!MishearingVerdict(testCase, text: testCase.spoken).passed)
        #expect(!MishearingVerdict(testCase, text: "cache").passed)
        let before = LongDictationRun(cleaner: "rules", scored: [], context: [passing])
        let after = LongDictationRun(
            cleaner: "rules", scored: [], context: [MishearingVerdict(testCase, text: testCase.spoken)])
        #expect(after.regressions(from: before) == ["context-cache-cash passed and now fails"])
        #expect(after.mismatch(with: before) == nil)
    }

    @Test("every context case has a word to keep, one to refuse, and a kept case for the plain meaning")
    func contextCorpus() {
        let cases = EvaluationCorpus.contextMishearing
        #expect(cases.count == 24)
        #expect(cases.allSatisfy { !$0.mustKeep.isEmpty && !$0.mustNotAdd.isEmpty })
        #expect(cases.allSatisfy { MishearingVerdict($0, text: $0.expected).passed })
        #expect(cases.count { $0.spoken == $0.expected } == 6)
        #expect(
            cases.filter { $0.spoken != $0.expected }.allSatisfy {
                !MishearingVerdict($0, text: $0.spoken).passed
            })
    }

    @Test("a run under another cleaner or over other text has no verdict")
    func mismatch() {
        let run = LongDictationRun(cleaner: "rules", scored: [scored("a", "")])
        #expect(run.mismatch(with: run) == nil)
        #expect(run.mismatch(with: LongDictationRun(cleaner: "shipping", scored: [scored("a", "")])) != nil)
        #expect(run.mismatch(with: LongDictationRun(cleaner: "rules", scored: [])) == "the cases changed, a")
        let other = LongDictationRun(cleaner: "rules", scored: [scored("a", "", against: "One word.")])
        #expect(run.mismatch(with: other) == "the cases changed, a")
    }

    @Test("a run reads back as written, and a missing or unwritable file is named")
    func storage() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "long-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let run = LongDictationRun(cleaner: "rules", scored: [scored("a", "The cache is full.")])
        let url = directory.appending(path: "run.json")
        try run.write(to: url)
        #expect(try LongDictationRun.read(from: url) == run)
        #expect(throws: EvaluationStoreError.self) { try run.write(to: directory) }
        try Data("{}".utf8).write(to: url)
        #expect(throws: EvaluationStoreError.self) { try LongDictationRun.read(from: url) }
        #expect(throws: EvaluationStoreError.self) {
            try LongDictationRun.read(from: directory.appending(path: "none.json"))
        }
    }

    @Test("the text run scores every dictation and context case")
    func texts() async {
        let dictation = LongDictation(
            id: "x", note: "", readable: false, terms: ["cache"],
            paragraphs: ["The {cache|cache|cash} is full."])
        let scored = await scorer.scoreTexts([dictation])
        #expect(scored.map(\.id) == ["x"])
        #expect(scored.first?.score.wrongTerms == ["cache"])
        let verdicts = await scorer.judgeContext(Array(EvaluationCorpus.contextMishearing.suffix(1)))
        #expect(verdicts.map(\.passed) == [true])
        let report = LongDictationReport.texts(scored, context: verdicts)
        #expect(report.contains("| x | 4 | 25.0% | 1 of 1 (100.0%) | 25.0 | 0.0 | 0 of 1 (0.0%) |"))
        #expect(report.contains("1 of 1 keep the meant word.\nFailing: none"))
        #expect(LongDictationReport.details(scored).contains("wrong terms: cache"))
    }

    @Test("a folder with no person's voice reports real voices as not measured")
    func voices() {
        let synthetic = scored("a", "The cache is full. We wait.", cohort: "synthesised-voice")
        let only = LongDictationReport.recordings([synthetic])
        #expect(only.contains("## Real voices: not measured"))
        #expect(only.contains("## Synthetic voices: synthesised-voice"))
        let real = scored("b", "", cohort: "reader-quiet", failure: "Nothing was heard.")
        let both = LongDictationReport.recordings([synthetic, real, real])
        #expect(both.contains("## Real voices: reader-quiet"))
        #expect(both.contains("| b (nothing inserted) |"))
        #expect(both.contains("b inserted nothing: Nothing was heard."))
        #expect(both.contains("| all | 12 |"))
    }

    @Test("a recording is dictated through the pipeline and scored on what was meant")
    func recording() async {
        let speech = FakeSpeechEngine(transcribeOutcome: .success(Transcription(text: "The cache is full.")))
        let replay = DictationReplay(speech: speech, cleaner: Self.rules)
        let read = recording(passage("Um, the cache is full.", written: "The cache is full."), cohort: nil)
        let audio = AudioSamples.canonical([Float](repeating: 0.2, count: 16_000))
        let result = await scorer.score(read, audio: audio, by: replay)
        #expect(result.failure == nil)
        #expect(result.cohort == RecordingCohort.unattributed)
        #expect(result.score.tally.wordErrors == 0)
    }

    @Test("a dictation that ends with nothing is scored as an empty text and says why")
    func failedRecording() async {
        let replay = DictationReplay(
            speech: FakeSpeechEngine(transcribeOutcome: .success(Transcription(text: ""))),
            cleaner: Self.rules)
        let read = recording(passage("The cache is full.", written: nil), cohort: "reader")
        let audio = AudioSamples.canonical([Float](repeating: 0.2, count: 8_000))
        let result = await scorer.score(read, audio: audio, by: replay)
        #expect(result.failure != nil)
        #expect(result.text.isEmpty)
        #expect(result.score.tally.wordErrorRate == 1)
        #expect(DictationReplay.ending(.idle) == .nothing("the dictation ended as idle"))
    }

    @Test("a passage whose meant text is unknown, or that is not English, is left out by name")
    func refusals() {
        #expect(LongDictationScorer.refusal(of: passage("a", written: nil)) == nil)
        #expect(LongDictationScorer.refusal(of: passage("a", written: nil, stressor: .falseStarts)) != nil)
        #expect(LongDictationScorer.refusal(of: passage("a", written: "a", stressor: .falseStarts)) == nil)
        #expect(LongDictationScorer.refusal(of: TranscriptionCorpus.hindi[0]) == "hindi is not scored here")
    }

    private func contextCase(_ id: String) throws -> EvaluationCase {
        try #require(EvaluationCorpus.contextMishearing.first { $0.id == id })
    }
}
