// Tests the time a release gives its language models, and the outcomes of answers asked for before it.
import Synchronization
import Testing
import UttrflowTestSupport

@testable import UttrflowAI
@testable import UttrflowCore

/// Keeps every outcome it is told.
private final class OutcomeList: TidyOutcomeRecording, Sendable {
    private let told = Mutex<[TidyOutcome]>([])
    func record(_ outcome: TidyOutcome) async { told.withLock { $0.append(outcome) } }
    var count: Int { told.withLock(\.count) }
}

@Suite("The time a release gives its language models", .timeLimit(.minutes(1)))
struct ModelDeadlineTests {
    private let request = TransformationRequest(transcription: .fixture())

    /// Runs the request against `router` until the models' time is up, once `model` has been asked.
    private func result(
        of router: TransformerRouter, asking model: StubTransformer, until deadline: Deadline,
        on clock: ManualClock
    ) async throws -> TransformationResult {
        let running = Task {
            try await ModelDeadline.$current.withValue(deadline) { try await router.transform(request) }
        }
        try await eventually { model.transformCount == 1 }
        await clock.advanceWhenSomethingIsWaiting(by: StageTimeout.modelsAfterRelease)
        return try await running.value
    }

    @Test("the rules answer once the person has waited long enough for a model")
    func aModelIsNotWaitedForPastTheTarget() async throws {
        let clock = ManualClock()
        let model = StubTransformer(kind: .foundationModels, hangs: true)
        let router = TransformerRouter(
            engines: [model, StubTransformer(kind: .rules)], preference: [.foundationModels, .rules],
            clock: clock)
        let deadline = Deadline(StageTimeout.modelsAfterRelease, clock: clock)

        let first = try await result(of: router, asking: model, until: deadline, on: clock)
        #expect(first.producedBy == .rules)

        // With the time spent, the next part goes straight to the rules.
        let next = try await ModelDeadline.$current.withValue(deadline) {
            try await router.transform(request)
        }
        #expect(next.producedBy == .rules)
        #expect(model.transformCount == 1)
    }

    @Test("a model that is the only engine is not waited for past the target either")
    func aModelAloneKeepsTheTarget() async throws {
        let clock = ManualClock()
        let model = StubTransformer(kind: .foundationModels, hangs: true)
        let router = TransformerRouter(engines: [model], preference: [.foundationModels], clock: clock)
        let deadline = Deadline(StageTimeout.modelsAfterRelease, clock: clock)

        await #expect(throws: TransformationError.noCapableTransformer) {
            try await result(of: router, asking: model, until: deadline, on: clock)
        }
    }

    @Test("what the engines did for an early answer is told once, and only when the answer is taken")
    func outcomesWaitForTheAnswer() async throws {
        let told = OutcomeList()
        let router = TransformerRouter(
            engines: [StubTransformer(kind: .rules)], preference: [.rules], clock: ManualClock(),
            outcomes: told)
        let early = ProvisionalOutcomes()
        _ = try await ProvisionalOutcomes.$current.withValue(early) { try await router.transform(request) }
        #expect(told.count == 0)

        await early.deliver()
        await early.deliver()
        #expect(told.count == 1)
    }
}
