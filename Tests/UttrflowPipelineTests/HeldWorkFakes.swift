// The tidiers and models the held-work tests ask: ones that count, stop, wait, fail or never answer.
import Synchronization

@testable import UttrflowAI
@testable import UttrflowCore

/// The rules, remembering every request they were given.
final class CountingCleaner: TranscriptCleaning, Sendable {
    private let asked = Mutex<[TransformationRequest]>([])

    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        asked.withLock { $0.append(request) }
        return try await RuleBasedTransformer().transform(request)
    }

    var requests: [TransformationRequest] { asked.withLock { $0 } }
}

/// A cleaner that runs a step of the test before it answers.
actor StoppingCleaner: TranscriptCleaning {
    private var step: @Sendable () async -> Void = {}
    private(set) var asked = 0

    func beforeAnswering(_ step: @escaping @Sendable () async -> Void) { self.step = step }

    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        asked += 1
        await step()
        return TransformationResult(text: request.transcription.text, producedBy: .rules)
    }
}

/// A cleaner that keeps its first answer back until it is let go, and has none if it was cancelled meanwhile.
actor HoldingCleaner: TranscriptCleaning {
    private var gate: CheckedContinuation<Void, Never>?
    private(set) var asked = 0

    var isHolding: Bool { gate != nil }

    func letGo() {
        gate?.resume()
        gate = nil
    }

    func clean(_ request: TransformationRequest) async throws(TransformationError) -> TransformationResult {
        asked += 1
        if asked == 1 { await withCheckedContinuation { gate = $0 } }
        if Task.isCancelled { throw .cancelled }
        return TransformationResult(text: request.transcription.text, producedBy: .rules)
    }
}

/// A model that finishes one part, marked by a word in capitals, and then never answers again.
actor HangingModel: TextTransformationEngine {
    static let mark = "QUEUE"
    let kind = TransformerKind.foundationModels
    private var hasAnswered = false
    private(set) var isHanging = false

    func availability(for request: TransformationRequest) async -> TransformerAvailability { .available }

    func transform(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> TransformationResult {
        guard hasAnswered else {
            hasAnswered = true
            let tidied = try await RuleBasedTransformer().transform(request).text
            return TransformationResult(
                text: tidied.replacingOccurrences(of: "queue", with: Self.mark), producedBy: kind)
        }
        isHanging = true
        while !Task.isCancelled { await Task.yield() }
        throw .cancelled
    }
}

/// A model that fails its first request and answers every one after it.
actor FailingOnceModel: TextTransformationEngine {
    let kind = TransformerKind.foundationModels
    private var hasFailed = false

    func availability(for request: TransformationRequest) async -> TransformerAvailability { .available }

    func transform(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> TransformationResult {
        guard hasFailed else {
            hasFailed = true
            throw .noCapableTransformer
        }
        return TransformationResult(text: request.transcription.text, producedBy: kind)
    }
}

/// How many outcomes the engines were reported to have.
final class OutcomeCount: TidyOutcomeRecording, Sendable {
    private let told = Mutex(0)
    func record(_ outcome: TidyOutcome) async { told.withLock { $0 += 1 } }
    var count: Int { told.withLock { $0 } }
}
