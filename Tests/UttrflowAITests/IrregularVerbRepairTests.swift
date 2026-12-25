import Foundation
import Testing

@testable import UttrflowAI
@testable import UttrflowCore

/// A spoken verb slip repaired to the right form is one word in two forms, so the meaning guard accepts it.
@Suite("Irregular verb repairs survive the meaning guard", .bug(id: 8481))
struct IrregularVerbRepairTests {
    /// The guard under test.
    private let sut = MeaningPreservationGuard()

    @Test(
        "accepts a verb form repair",
        arguments: [
            ("she have a car", "She has a car."),
            ("last week we meet the new client", "Last week we met the new client."),
            ("yesterday i buy a new phone", "Yesterday I bought a new phone."),
            ("yesterday he tell me the plan", "Yesterday he told me the plan."),
            ("yesterday i get a parcel", "Yesterday I got a parcel."),
            ("yesterday we make a cake", "Yesterday we made a cake."),
            ("yesterday they leave early", "Yesterday they left early."),
            ("yesterday i find a pen", "Yesterday I found a pen."),
            ("yesterday i pay the bill", "Yesterday I paid the bill."),
            ("yesterday i know the answer", "Yesterday I knew the answer."),
            ("he has went home", "He has gone home."),
        ]
    )
    func acceptsRepair(kept: String, rewritten: String) {
        let v = sut.verdict(draft: Draft(text: kept), rewritten: rewritten, grammar: .repair)
        #expect(v.isAccepted)
    }

    @Test(
        "still refuses a repair that loses or changes the verb",
        arguments: [
            ("yesterday i buy a new phone", "Yesterday I sold a new phone."),
            ("yesterday he tell me the plan", "Yesterday he sent me the plan."),
            ("yesterday they leave early", "Yesterday they met early."),
            ("yesterday i pay the bill", "Yesterday the bill."),
            ("i have notes", "I had notes."),
        ]
    )
    func refusesLostVerb(kept: String, rewritten: String) {
        let v = sut.verdict(draft: Draft(text: kept), rewritten: rewritten, grammar: .repair)
        #expect(!v.isAccepted)
    }
}
