import Testing
import UttrflowCore
import UttrflowEval

@testable import UttrflowAI

@Suite("Software senses over the evaluation corpus")
struct SoftwareSenseCorpusTests {
    private static func offers(
        in text: String, for destination: Destination, needing fewest: Int = 2
    ) -> [String] {
        let said = Draft(text: text).words.filter { !$0.isLayoutMark }.map(\.text)
        return SoftwareSenseCandidates.sensed(
            in: said, for: Situation(app: .unknown, insertion: .unknown, destination: destination),
            needing: fewest
        ).sorted().map { WordShape(said[$0]).key }
    }

    @Test("In plain text no word of a correct sentence is offered a software sense.")
    func correctPlainTextIsLeftAlone() {
        let offered = EvaluationCorpus.all.flatMap { Self.offers(in: $0.expected, for: .plain) }
        print("software senses, plain: \(offered)")
        #expect(offered.isEmpty, "\(offered)")
    }

    @Test("For a person whose usual topic is software, at most 8 words of correct plain text are offered one.")
    func usualTopicIsBounded() {
        let offered = EvaluationCorpus.all.flatMap { Self.offers(in: $0.expected, for: .plain, needing: 1) }
        print("software senses, plain, usual topic: \(offered)")
        #expect(offered.count <= 8, "\(offered)")
    }

    @Test("Read as if every text went to a code editor, at most 25 words are offered one.")
    func codeEditorIsBounded() {
        let offered = EvaluationCorpus.all.flatMap { Self.offers(in: $0.expected, for: .codeEditor) }
        print("software senses, code editor: \(offered)")
        #expect(offered.count <= 25, "\(offered)")
    }

    @Test("Programmer pairs in a code editor: the meant word is offered for the seven the list holds.")
    func programmerPairs() {
        let found = HomophoneConfidence.programmerPairs.filter { pair in
            SoftwareSenseCandidates.senses(soundingLike: pair.other).contains(pair.meant)
        }
        #expect(found.map(\.meant) == ["cache", "byte", "root", "queue", "sync", "suite", "kernel"])
    }
}
