// The five measures printed: a row per dictation, a total per kind of voice, and real speech named when there is none.
import Foundation

/// The report `uttrflow-eval long-dictation` prints.
package struct LongDictationReport: Sendable {
    private static let heading = """
        | Dictation | Words | Word error rate | Wrong terms | Do not belong /100 | False stops /100 | No edit needed |
        |---|---:|---:|---:|---:|---:|---:|
        """

    /// The report on dictations scored from text alone, and on the context cases.
    package static func texts(_ scored: [ScoredDictation], context: [MishearingVerdict]) -> String {
        let passed = context.count(where: \.passed)
        let failed = context.filter { !$0.passed }.map(\.id)
        return """
            ## Text only: the transcript is written, so recognition is not measured

            \(table(scored))

            Context-dependent mishearings: \(passed) of \(context.count) keep the meant word.
            Failing: \(failed.isEmpty ? "none" : failed.joined(separator: ", "))
            """
    }

    /// The report on a folder of recordings, real voices apart from synthetic ones and never added together.
    package static func recordings(_ scored: [ScoredDictation]) -> String {
        let synthetic = scored.filter { RecordingCohort.isSynthetic($0.cohort ?? "") }
        let real = scored.filter { !RecordingCohort.isSynthetic($0.cohort ?? "") }
        return [("Real voices", real), ("Synthetic voices", synthetic)].map { name, group in
            let cohorts = Set(group.compactMap(\.cohort)).sorted().joined(separator: ", ")
            return group.isEmpty
                ? "## \(name): not measured\n\nNo recording in this folder is one."
                : "## \(name): \(cohorts)\n\n\(table(group))"
        }.joined(separator: "\n\n")
    }

    /// Each dictation's faults and final text, for reading a count by eye.
    package static func details(_ scored: [ScoredDictation]) -> String {
        scored.map { dictation in
            let faults = [
                ("wrong terms", dictation.score.wrongTerms),
                ("do not belong", dictation.score.strangeWords),
                ("false stops", dictation.score.falseStops),
            ].map { name, words in "  \(name): \(words.isEmpty ? "none" : words.joined(separator: ", "))" }
            return ([dictation.id] + faults + ["", dictation.text]).joined(separator: "\n")
        }.joined(separator: "\n\n")
    }

    private static func table(_ scored: [ScoredDictation]) -> String {
        let total = scored.map(\.score.tally).reduce(FinalTextTally(), +)
        let rows = scored.map {
            row($0.id + ($0.failure == nil ? "" : " (nothing inserted)"), $0.score.tally)
        }
        let failures = scored.compactMap { dictation in
            dictation.failure.map { "\(dictation.id) inserted nothing: \($0)" }
        }
        let lines = [heading] + rows + (scored.count > 1 ? [row("all", total)] : [])
        return (lines + (failures.isEmpty ? [] : [""] + failures)).joined(separator: "\n")
    }

    private static func row(_ name: String, _ tally: FinalTextTally) -> String {
        let cells = [
            name, "\(tally.referenceWords)", percent(tally.wordErrorRate),
            "\(tally.wrongTerms) of \(tally.terms) (\(percent(tally.wrongTermShare)))",
            String(format: "%.1f", tally.strangeWordsPerHundred),
            String(format: "%.1f", tally.falseStopsPerHundred),
            "\(tally.cleanSentences) of \(tally.sentences) (\(percent(tally.cleanSentenceShare)))",
        ]
        return "| " + cells.joined(separator: " | ") + " |"
    }

    private static func percent(_ share: Double) -> String { String(format: "%.1f%%", share * 100) }
}
