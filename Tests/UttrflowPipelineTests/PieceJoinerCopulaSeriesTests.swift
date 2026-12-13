import Testing
import UttrflowCore

@testable import UttrflowPipeline

@Suite("A numbered series cut into pieces is listed when the pieces are joined", .bug(id: 8464))
struct PieceJoinerCopulaSeriesTests {
    @Test("lists items a pause cut apart")
    func listsAcrossPieces() {
        let joined = PieceJoiner.laidOut(
            [
                "I want to finish three things.", "Number 1 is call the bank.",
                "Number 2 is book the venue.", "Number 3 is send the invites.",
            ], under: DestinationFormatter.standard(for: .document))
        #expect(
            joined
                == "I want to finish three things\n1. Call the bank\n2. Book the venue\n3. Send the invites")
    }

    private func document(_ pieces: [String], steps: CleaningSteps = .default) -> String {
        PieceJoiner.laidOut(pieces, under: DestinationFormatter.standard(for: .document), steps: steps)
    }

    @Test("keeps a repeated label on its own item")
    func keepsLabels() {
        let joined = document([
            "Reason number 1 is speed.", "Reason number 2 is cost.", "Reason number 3 is trust.",
        ])
        #expect(joined == "Reason 1: speed\nReason 2: cost\nReason 3: trust")
    }

    @Test("leaves numbers that are only mentioned")
    func leavesMentions() {
        let pieces = [
            "The number one is missing.", "The number two is broken.", "The number three is ready.",
        ]
        #expect(document(pieces) == pieces.joined(separator: " "))
    }

    @Test("leaves the series when layout words are switched off")
    func leavesWhenOff() {
        let pieces = [
            "Number 1 is call the bank.", "Number 2 is book the venue.", "Number 3 is send the invites.",
        ]
        #expect(
            !document(pieces, steps: CleaningSteps.default.setting(.layoutWords, isOn: false)).contains("1. ")
        )
    }
}
