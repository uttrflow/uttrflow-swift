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

    @Test("the later of a mark name and a stop name is the one written")
    func writesTheLaterName() {
        let pass = SpokenPunctuationPass()
        #expect(pass.apply(Draft(text: "pass comma period")).text == "pass.")
        #expect(pass.apply(Draft(text: "pass period")).text == "pass.")
    }

    @Test("a dash never takes the first word of the final stop name")
    func leavesTheStopNameWhole() {
        let written = SpokenPunctuationPass(destination: .terminal)
            .apply(Draft(text: "echo alpha dash full stop")).text
        #expect(!written.contains("-full") && !written.hasSuffix("stop"))
    }
}
