// One run of the long dictations: the five measures of each, and the baseline a later run may not fall below.
package import Foundation
package import UttrflowCore
import UttrflowPipeline

/// One long dictation's final text and its score, under the voice that read it.
package struct ScoredDictation: Sendable, Equatable {
    package let id: String
    /// The recording's cohort; nil for a dictation scored from text alone.
    package let cohort: String?
    package let text: String
    package let score: FinalTextScore
    /// Why nothing was inserted, when nothing was; the dictation is still scored, as an empty text.
    package let failure: String?

    package init(
        id: String, cohort: String? = nil, text: String, score: FinalTextScore, failure: String? = nil
    ) {
        self.id = id
        self.cohort = cohort
        self.text = text
        self.score = score
        self.failure = failure
    }
}

/// One context-dependent mishearing, judged on the word the sentences around it call for and not on exact wording.
package struct MishearingVerdict: Sendable, Equatable {
    package let id: String
    package let text: String
    /// The meant word stands, the sound-alike does not, and the rest of the text is still what was said.
    package let passed: Bool

    init(_ testCase: EvaluationCase, text: String) {
        let score = Scorer.score(text, against: testCase)
        id = testCase.id
        self.text = text
        passed = score.keptEverythingRequired && score.invented.isEmpty && score.similarity >= 0.8
    }
}

/// What one run of the long dictations measured, kept so a later run is compared with it.
package struct LongDictationRun: Sendable, Equatable, Codable {
    /// The clean-up engine that wrote the texts, since two engines' runs are not one measurement.
    package let cleaner: String
    package let dictations: [String: FinalTextTally]
    /// The dictations a synthetic voice read, so real speech is never judged by a total that holds them.
    package let synthetic: [String]
    /// The context cases that passed; the rest of `contextCases` failed.
    package let contextPassed: [String]
    package let contextCases: Int

    package init(cleaner: String, scored: [ScoredDictation], context: [MishearingVerdict] = []) {
        self.cleaner = cleaner
        dictations = Dictionary(
            scored.map { ($0.id, $0.score.tally) }, uniquingKeysWith: { first, _ in first })
        synthetic = scored.filter { RecordingCohort.isSynthetic($0.cohort ?? "") }.map(\.id).sorted()
        contextPassed = context.filter(\.passed).map(\.id).sorted()
        contextCases = context.count
    }

    /// Why this run cannot be held to `baseline`, or nil when it can.
    package func mismatch(with baseline: Self) -> String? {
        guard cleaner == baseline.cleaner else {
            return "the baseline was written by the \(baseline.cleaner) cleaner and this run by \(cleaner)"
        }
        let changed = Set(dictations.keys).union(baseline.dictations.keys).filter { id in
            guard let now = dictations[id], let before = baseline.dictations[id] else { return true }
            return !now.sameReference(as: before)
        }
        guard changed.isEmpty, contextCases == baseline.contextCases else {
            return (["the cases changed"] + changed.sorted()).joined(separator: ", ")
        }
        guard synthetic == baseline.synthetic else {
            return "a dictation read by a person in one run is synthetic in the other"
        }
        return nil
    }

    /// Each measure whose total is worse than in `baseline`, real and synthetic voices apart, and each context case it passed that fails now.
    package func regressions(from baseline: Self) -> [String] {
        let measures = [false, true].flatMap { isSynthetic in
            zip(total(synthetic: isSynthetic).faults, baseline.total(synthetic: isSynthetic).faults)
                .filter { now, before in now.count > before.count }
                .map { now, before in
                    (isSynthetic ? "synthetic voices: " : "") + "\(now.name) \(before.count) -> \(now.count)"
                }
        }
        return measures
            + Set(baseline.contextPassed).subtracting(contextPassed).sorted().map {
                "\($0) passed and now fails"
            }
    }

    private func total(synthetic isSynthetic: Bool) -> FinalTextTally {
        dictations.filter { synthetic.contains($0.key) == isSynthetic }.values.reduce(FinalTextTally(), +)
    }

    package func write(to url: URL) throws(EvaluationStoreError) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .readable
        do {
            try (encoder.encode(self) + Data("\n".utf8)).write(to: url, options: .atomic)
        } catch {
            throw .couldNotWrite(path: url.lastPathComponent, reason: "\(error)")
        }
    }

    package static func read(from url: URL) throws(EvaluationStoreError) -> Self {
        guard let data = FileManager.default.contents(atPath: url.path) else {
            throw .couldNotRead(path: url.lastPathComponent, reason: "there is no such file")
        }
        do {
            return try JSONDecoder().decode(Self.self, from: data)
        } catch {
            throw .couldNotRead(path: url.lastPathComponent, reason: "\(error)")
        }
    }
}

/// Runs the long dictations and the context cases, from their written transcripts or from a folder of recordings.
package struct LongDictationScorer: Sendable {
    private let cleaner: any TranscriptCleaning
    private let sameForm: FinalTextScore.SameForm

    package init(cleaner: any TranscriptCleaning, sameForm: @escaping FinalTextScore.SameForm) {
        self.cleaner = cleaner
        self.sameForm = sameForm
    }

    /// Every long dictation cleaned from the transcript its file says the recogniser heard; no audio is read.
    package func scoreTexts(_ dictations: [LongDictation] = LongDictation.all) async -> [ScoredDictation] {
        var scored: [ScoredDictation] = []
        for dictation in dictations {
            let text = await clean(dictation.heard, seeing: .unknown)
            scored.append(
                ScoredDictation(id: dictation.id, text: text, score: score(text, against: dictation.passage)))
        }
        return scored
    }

    /// Every context case cleaned as one piece.
    package func judgeContext(
        _ cases: [EvaluationCase] = EvaluationCorpus.contextMishearing
    ) async -> [MishearingVerdict] {
        var verdicts: [MishearingVerdict] = []
        for testCase in cases {
            verdicts.append(
                MishearingVerdict(
                    testCase, text: await clean([testCase.transcription], seeing: testCase.context)))
        }
        return verdicts
    }

    /// One recording dictated by `replay` and scored against what its passage meant.
    package func score(
        _ recorded: RecordedPassage, audio: AudioSamples, by replay: DictationReplay
    ) async -> ScoredDictation {
        let ending = await replay.dictate(audio)
        let failure: String? =
            switch ending {
            case .inserted: nil
            case .nothing(let reason): reason
            }
        return ScoredDictation(
            id: recorded.id, cohort: recorded.cohort?.id ?? RecordingCohort.unattributed, text: ending.text,
            score: score(ending.text, against: Self.current(recorded.passage)), failure: failure)
    }

    /// Why a recording's final text cannot be scored, or nil when it can.
    package static func refusal(of passage: TranscriptionCase) -> String? {
        guard passage.language == .english else { return "\(passage.language.rawValue) is not scored here" }
        guard passage.written != nil || passage.stressor != .falseStarts else {
            return "it is read with false starts and its meant text is not written down"
        }
        return nil
    }

    /// The passage as the corpus has it now when the reading is unchanged, so a mended reference scores old audio.
    private static func current(_ passage: TranscriptionCase) -> TranscriptionCase {
        PassageSet.long.passages.first { $0.id == passage.id && $0.prompt == passage.prompt } ?? passage
    }

    private func score(_ text: String, against passage: TranscriptionCase) -> FinalTextScore {
        FinalTextScore.measure(
            text, against: passage.written ?? passage.romanised, terms: passage.mustKeep, sameForm: sameForm)
    }

    private func clean(_ heard: [Transcription], seeing context: AppContext) async -> String {
        let pipeline = LayerAblation.recordedChain(
            QualityLayers(), DictationReplay.emptyDictionary, { _ in [] }, cleaner)
        return await pipeline.clean(heard, seeing: context).text ?? ""
    }
}
