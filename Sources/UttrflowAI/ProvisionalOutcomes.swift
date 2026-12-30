// What the engines did for an answer asked for before anybody needed it, kept until it is used.
import Synchronization
import UttrflowCore

/// The outcomes of one early answer: told to their recorder when the answer is taken, and to nobody when it is not.
package final class ProvisionalOutcomes: Sendable {
    /// Where the router leaves its outcomes, or `nil` where every answer is used.
    @TaskLocal package static var current: ProvisionalOutcomes?

    private let held = Mutex<[(outcome: TidyOutcome, recorder: any TidyOutcomeRecording)]>([])

    package init() {}

    func hold(_ outcome: TidyOutcome, for recorder: any TidyOutcomeRecording) {
        held.withLock { $0.append((outcome, recorder)) }
    }

    /// Tells each recorder what was kept for it, once.
    package func deliver() async {
        let kept = held.withLock { held in
            defer { held = [] }
            return held
        }
        for (outcome, recorder) in kept { await recorder.record(outcome) }
    }
}
