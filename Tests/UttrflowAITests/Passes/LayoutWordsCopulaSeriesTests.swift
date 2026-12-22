import Testing
import UttrflowCore

@testable import UttrflowAI

@Suite("A series of numbered items each introduced with is", .bug(id: 8464))
struct LayoutWordsCopulaSeriesTests {
    private func cleaned(_ text: String) -> String {
        LayoutWordsPass().apply(Draft(text: text)).text
    }

    @Test(
        "is listed when three or more are counted from one",
        arguments: [
            (
                "I want to finish three things number one is call the bank number two is book the venue number three is send the invites",
                "I want to finish three things\n1. call the bank\n2. book the venue\n3. send the invites"
            ),
            (
                "Here is the plan. Number 1 is call the bank. Number 2 is book the venue. Number 3 is send the invites.",
                "Here is the plan.\n1. call the bank.\n2. book the venue.\n3. send the invites."
            ),
        ])
    func listed(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test("keeps the label of every item")
    func keepsEveryLabelledItem() {
        let text = cleaned(
            "reason number one is speed reason number two is cost reason number three is trust")
        #expect(text == "Reason 1: speed\nReason 2: cost\nReason 3: trust")
    }

    @Test(
        "keeps the words when the series is broken",
        arguments: [
            "Number one. Is broken. Number two. Is missing. Number three. Is ready.",
            "Number 3 is bronze. Number 1 is gold. Number 2 is silver.",
            "number one was broken. number two is working. number three is missing.",
            "The bus number one is late. The bus number two is full. The bus number three is here.",
            "our phone number one is for sales our phone number two is for support our phone number three is for billing",
            "my top reason number one is speed my top reason number two is cost my top reason number three is trust",
        ])
    func keptAsWords(input: String) {
        #expect(cleaned(input) == input)
    }
}
