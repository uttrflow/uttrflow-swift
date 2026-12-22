// Tests the clean-up scorer, runner, report and corpus hygiene.
import Foundation
import Synchronization
import Testing

@testable import UttrflowAI
@testable import UttrflowCore
@testable import UttrflowEval

@Suite("The corpus and the prompt must not overlap")
struct CorpusIndependenceTests {
    /// Compares on words alone, so punctuation or case cannot hide a reused sentence.
    private func normalise(_ text: String) -> String {
        Scorer.tokens(text).joined(separator: " ")
    }

    private func quotedFragments(in text: String) -> [String] {
        let pattern = #""([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let range = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[range])
        }
    }

    /// Quoted fragments are checked whole from three words, stricter than the audit's default, since a rule quotes slips.
    private func knownContamination(in prompt: PromptBuilder) -> [(caseID: String, fragment: String)] {
        let instructions =
            [prompt.contract] + prompt.blocks.values.sorted { $0.id.rawValue < $1.id.rawValue }.map(\.rules)
        let fragments =
            instructions + instructions.flatMap(quotedFragments(in:))
            + prompt.contractExamples
            .flatMap(\.sentences)
            + prompt.blocks.values.sorted { $0.id.rawValue < $1.id.rawValue }.flatMap(\.examples).flatMap(
                \.sentences)
        let audit = ContaminationAudit(passages: ContaminationAudit.corpusPassages, shortestPhrase: 3)
        return fragments.flatMap { fragment in
            audit.findings(in: fragment, asset: "prompt").map { (caseID: $0.caseID, fragment: fragment) }
        }
    }

    /// Quoted rule fragments and worked examples cannot give a case's answer away.
    @Test("no corpus case appears in prompt rules or worked examples")
    func corpusIsNotInThePrompt() {
        #expect(knownContamination(in: .standard).isEmpty)
    }

    @Test("finds an exact corpus leak quoted in a rule")
    func detectsKnownRuleLeak() {
        let prompt = PromptBuilder(
            contract: "",
            contractExamples: [],
            blocks: [
                "plain": PromptBlock(
                    id: "plain", rules: #"Fix the slip: "there is three" → "there are three"."#,
                    examples: [])
            ])

        #expect(
            knownContamination(in: prompt).contains {
                $0.caseID == "agreement-there-is" && $0.fragment == "there is three"
            })
    }

    @Test("finds a corpus leak in either half of a worked example")
    func detectsKnownWorkedExampleLeak() {
        let prompt = PromptBuilder(
            contract: "",
            contractExamples: [
                WorkedExample(
                    spoken: "there is three of them waiting outside",
                    cleaned: "There are three of them waiting outside.")
            ],
            blocks: [:])

        #expect(
            knownContamination(in: prompt).contains {
                $0.caseID == "agreement-there-is"
                    && normalise($0.fragment) == "there is three of them waiting outside"
            })
    }

    @Test("finds a worked example that restates a run inside a longer corpus case")
    func detectsWorkedExampleRunLeak() {
        let prompt = PromptBuilder(
            contract: "",
            contractExamples: [
                WorkedExample(
                    spoken: "I'll probably be about 20 minutes late to the meeting",
                    cleaned: "I'll probably be about 20 minutes late to the meeting.")
            ],
            blocks: [:])

        #expect(
            knownContamination(in: prompt).contains {
                $0.caseID == "late-to-meeting"
                    && normalise($0.fragment) == "i ll probably be about 20 minutes late to the meeting"
            })
    }

    /// An input that closely matches a rule fragment or example can make a model repeat it.
    @Test("no corpus case is a near-copy of any prompt rule or worked example")
    func corpusIsNotNearlyInThePrompt() {
        let instructions =
            [PromptBuilder.standard.contract]
            + PromptBuilder.standard.blocks.values.sorted { $0.id.rawValue < $1.id.rawValue }.map(\.rules)
        let promptFragments =
            instructions.flatMap(quotedFragments(in:))
            + PromptBuilder.standard.contractExamples.flatMap(\.sentences)
            + PromptBuilder.standard.blocks.values.sorted { $0.id.rawValue < $1.id.rawValue }
            .flatMap(\.examples).flatMap(\.sentences)

        for testCase in EvaluationCorpus.all {
            let corpusWords = Set(Scorer.tokens(testCase.spoken))
            guard corpusWords.count >= 5 else { continue }
            for fragment in promptFragments {
                let fragmentWords = Set(Scorer.tokens(fragment))
                let share = Double(corpusWords.intersection(fragmentWords).count) / Double(corpusWords.count)
                #expect(
                    share < 0.7, "\(testCase.id) overlaps prompt fragment \(fragment) by \(Int(share * 100))%"
                )
            }
        }
    }

    @Test("finds every block's worked examples, both halves of each")
    func readsTheExamples() {
        let examples = PromptBuilder.standard.allWorkedExamples
        let shown = Set(
            (PromptContract.examples + PromptContract.correctingExamples
                + PromptBlocks.standard.values.flatMap(\.examples)).flatMap(\.sentences))
        #expect(
            Set(examples) == shown && examples.count == shown.count,
            "expected both halves of every block's examples")
        #expect(examples.contains("When does the library close on Sunday?"))
        #expect(examples.contains("42 units shipped in week 9"))
        for destination in Destination.allCases {
            #expect(Set(PromptBuilder.standard.workedExamples(for: destination)).isSubset(of: Set(examples)))
        }
    }

    /// Hindi is spoken into the corpus in either alphabet, and every reference is written in the Latin one.
    @Test("expects Hindi written in the Latin alphabet")
    func hindiReferencesAreRomanised() {
        let devanagari: (Character) -> Bool = { ("\u{0900}"..."\u{097F}").contains($0) }
        for testCase in EvaluationCorpus.cases(for: .hindi) {
            #expect(!testCase.expected.contains(where: devanagari), "\(testCase.id) still expects Devanagari")
        }
        #expect(
            EvaluationCorpus.cases(for: .hindi).contains { $0.spoken.contains(where: devanagari) },
            "no Hindi case has Devanagari to romanise")
    }
}

/// A grammar case that asks for a repair must fail the sentence as spoken, or it credits a repair nobody made.
