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

    private func instructions(for request: TransformationRequest) async throws -> String? {
        let model = FakeCleanupModel { _ in request.transcription.text }
        let sut = GenerativeTextTransformer(kind: .foundationModels, model: model)
        _ = try? await sut.transform(request)
        return model.calls.first?.instructions
    }

    @Test("gives the correcting instructions only when it is on", arguments: [true, false])
    func prompt(correctsEnglish: Bool) async throws {
        let sent = try await instructions(for: request(correctsEnglish: correctsEnglish))
        let builder = PromptBuilder.standard
        let grammar: GrammarPolicy = correctsEnglish ? .repair : .asSpoken
        #expect(sent == builder.instructions(for: .document, grammar: grammar))
    }

    @Test("romanised Hindi is sent the instructions that leave grammar alone")
    func hindiIsNotCorrected() async throws {
        let hindi = TransformationRequest(
            transcription: Transcription(text: "acha main kal office aaunga"),
            context: AppContext(bundleIdentifier: "com.apple.TextEdit"), profile: UserProfile())
        let sent = try await instructions(for: hindi)
        #expect(sent == PromptBuilder.standard.instructions(for: .document, grammar: .asSpoken))
    }
}
