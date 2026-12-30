import Testing
import UttrflowCore
import UttrflowDictionary

@testable import UttrflowAI

@Suite("Software senses: an everyday word offered for its sound-alike in a dictation about software")
struct SoftwareSenseCandidatesTests {
    private static func situation(_ destination: Destination) -> Situation {
        Situation(app: .unknown, insertion: .unknown, destination: destination)
    }

    private static func readings(
        of heard: String, in text: String, for destination: Destination = .plain
    ) async -> [String] {
        await DoubtfulWords.standard.spans(in: .heard(text), for: situation(destination))
            .filter { $0.heard == heard }.flatMap(\.candidates).map(\.spelling)
    }

    @Test(
        "offers the software word when two other software words are said",
        arguments: [
            ("cue", "queue", "the worker takes the next job from the cue"),
            ("quarry", "query", "the quarry joins four tables on the server"),
            ("brunch", "branch", "rebase the brunch before you merge"),
            ("threat", "thread", "the lock is held by a background threat in the worker"),
            ("cash", "cache", "restart the server and clear the cash after the deploy"),
            ("cues", "queues", "both cues share one worker and one database"),
        ])
    func offersInSoftwareTalk(heard: String, meant: String, text: String) async {
        #expect(await Self.readings(of: heard, in: text).contains(meant))
    }

    @Test(
        "offers nothing in everyday speech",
        arguments: [
            ("cash", "bring cash because the machine takes only coins"),
            ("cue", "the light was her cue for the second scene"),
            ("brunch", "book a table for brunch on sunday"),
            ("sink", "the kitchen sink is blocked again"),
            ("route", "take the coast route to the port"),
            ("sweet", "the host was very sweet and saved us a table"),
            ("brunch", "book a table for brunch and tell the client we will be six"),
        ])
    func offersNothingInEverydaySpeech(heard: String, text: String) async {
        #expect(await Self.readings(of: heard, in: text).isEmpty)
    }

    @Test("a code editor is evidence enough, and plain text with one software word is not")
    func destinationIsEvidence() async {
        #expect(await Self.readings(of: "cash", in: "clear the cash first", for: .codeEditor) == ["cache"])
        #expect(await Self.readings(of: "cash", in: "clear the cash on the server").isEmpty)
    }

    private static func readings(
        in text: String, mix: [Destination: Double]
    ) async -> [String] {
        await DoubtfulWords.including(dictionary: { PhoneticIndex(entries: []) }, usualMix: { mix })
            .spans(in: .heard(text), for: situation(.plain)).flatMap(\.candidates).map(\.spelling)
    }

    @Test("one software word is enough for a usual topic of software, and none is not")
    func usualTopicLowersTheEvidence() async {
        let engineer: [Destination: Double] = [.codeEditor: 0.4, .messaging: 0.6]
        let writer: [Destination: Double] = [.document: 0.9, .codeEditor: 0.1]
        let one = "clear the cash on the server"
        #expect(await Self.readings(in: one, mix: engineer).contains("cache"))
        #expect(await Self.readings(in: one, mix: writer).isEmpty)
        #expect(await Self.readings(in: one, mix: [:]).isEmpty)
        let coins = "bring cash because the machine takes only coins"
        #expect(await Self.readings(in: coins, mix: engineer).isEmpty)
        #expect(await Self.readings(in: "the light was her cue for the second scene", mix: engineer).isEmpty)
    }

    @Test("never offers a reading for a software word or a form of one")
    func softwareWordsStand() {
        for word in ["cache", "queued", "threads", "commits", "queries", "root", "route"] {
            #expect(SoftwareSenseCandidates.senses(soundingLike: word).isEmpty, "\(word)")
        }
    }

    @Test("an -ing form is never offered a base word it is near in sound")
    func ingFormsStand() {
        #expect(PhonemeLexicon.shared.soundsConfusable("coming", "commit"))
        #expect(SoftwareSenseCandidates.senses(soundingLike: "coming").isEmpty)
    }

    @Test("a short word is offered only for one said exactly alike")
    func shortWordsNeedTheSameSound() {
        #expect(SoftwareSenseCandidates.senses(soundingLike: "bite") == ["byte"])
        #expect(SoftwareSenseCandidates.senses(soundingLike: "write").isEmpty)
        #expect(SoftwareSenseCandidates.senses(soundingLike: "boat").isEmpty)
    }

    @Test("the guard accepts the offered software word and refuses it where it was not offered")
    func guardJudges() async {
        let draft = Draft.heard("the worker takes the next job from the cue")
        let spans = await DoubtfulWords.standard.spans(in: draft, for: Self.situation(.plain))
        let written = "The worker takes the next job from the queue."
        let judge = MeaningPreservationGuard()
        #expect(judge.verdict(draft: draft, rewritten: written, offering: spans).isAccepted)
        #expect(!judge.verdict(draft: draft, rewritten: written).isAccepted)
    }
}
