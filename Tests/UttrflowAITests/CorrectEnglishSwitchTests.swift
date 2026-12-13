import Testing
import UttrflowCore

@testable import UttrflowAI

@Suite("Switching English correction off", .bug(id: 8461))
struct CorrectEnglishSwitchTests {
    private let spoken = "the upload is fail"

    private func request(correctsEnglish: Bool) -> TransformationRequest {
        TransformationRequest(
            transcription: Transcription(text: spoken),
            context: AppContext(bundleIdentifier: "com.apple.TextEdit"),
            profile: UserProfile(correctsEnglish: correctsEnglish))
    }

    @Test("judges the rewrite as spoken", arguments: [(true, GrammarPolicy.repair), (false, .asSpoken)])
    func policy(correctsEnglish: Bool, expected: GrammarPolicy) {
        let formatter = DestinationFormatter.standard(for: .document)
        let resolved = GrammarPolicy.resolved(
            for: request(correctsEnglish: correctsEnglish), draft: Draft(text: spoken), formatter: formatter)
        #expect(resolved == expected)
    }

    @Test("tells the model only when it is off", arguments: [true, false])
    func prompt(correctsEnglish: Bool) {
        let prompt = PromptBuilder.standard.userPrompt(for: request(correctsEnglish: correctsEnglish))
        #expect(prompt.contains(PromptBuilder.uncorrectedLine) != correctsEnglish)
    }
}
