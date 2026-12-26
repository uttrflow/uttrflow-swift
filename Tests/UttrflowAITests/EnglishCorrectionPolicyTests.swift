import Testing
import UttrflowCore

@testable import UttrflowAI

@Suite("English is always corrected in prose", .bug(id: 8461))
struct EnglishCorrectionPolicyTests {
    private let spoken = "the upload is fail"

    private var request: TransformationRequest {
        TransformationRequest(
            transcription: Transcription(text: spoken),
            context: AppContext(bundleIdentifier: "com.apple.TextEdit"),
            profile: UserProfile())
    }

    @Test("judges the rewrite as a repair")
    func policy() {
        let formatter = DestinationFormatter.standard(for: .document)
        let resolved = GrammarPolicy.resolved(
            for: request, draft: Draft(text: spoken), formatter: formatter)
        #expect(resolved == .repair)
    }

    private func instructions(for request: TransformationRequest) async throws -> String? {
        let model = FakeCleanupModel { _ in request.transcription.text }
        let sut = GenerativeTextTransformer(kind: .foundationModels, model: model)
        _ = try? await sut.transform(request)
        return model.calls.first?.instructions
    }

    @Test("gives the correcting instructions")
    func prompt() async throws {
        let sent = try await instructions(for: request)
        #expect(sent == PromptBuilder.standard.instructions(for: .document, grammar: .repair))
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
