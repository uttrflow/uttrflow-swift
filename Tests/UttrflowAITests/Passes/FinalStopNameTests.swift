import Testing
import UttrflowCore

@testable import UttrflowAI

@Suite("A mark name before a final full stop name is read on the first run", .bug(id: 8466))
struct FinalStopNameTests {
    @Test(arguments: ["pass comma period", "call comma full stop"])
    func readsBothNamesAtOnce(input: String) {
        let pass = SpokenPunctuationPass()
        let once = pass.apply(Draft(text: input))
        #expect(!once.text.contains("comma"))
        #expect(pass.apply(once).text == once.text)
    }
}
