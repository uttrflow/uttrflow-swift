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
}
