// Keeps the parts tidied while the key is held, and hands them to the release. See `Docs/early-transcription.md`.
import UttrflowAI
import UttrflowCore

extension DictationPipeline {
    /// The words worked out while the key is held; none is shown, and a cancel drops them all.
    struct HeldWork {
        var recognising: Task<Recognised, Never>?
        /// The wait for more audio, cut short when the key comes up.
        var pause: Task<Void, Never>?
        /// The reading of the open audio, stopped when the key comes up.
        var reading: Task<HeardWindow?, Never>?
        /// The parts asked of the tidier early, in order.
        var answers: [EarlyAnswer] = []

        mutating func cancel() {
            recognising?.cancel()
            pause?.cancel()
            reading?.cancel()
            dropAnswers(except: [])
            self = HeldWork()
        }

        /// Stops tidying every part the finished text does not hold.
        mutating func dropAnswers(except requests: [TransformationRequest]) {
            for asked in answers where !requests.contains(asked.request) { asked.answer.cancel() }
            answers.removeAll { !requests.contains($0.request) }
        }
    }

    /// One part tidied before release, taken only by a request that is exactly the same.
    struct EarlyAnswer {
        let request: TransformationRequest
        let answer: Task<TransformationResult?, Never>
        /// What the engines did, told to nobody until the answer is taken.
        let outcomes: ProvisionalOutcomes
        /// Whether the answer can be read without a wait.
        var isFinished = false
    }

    /// Starts tidying one part, after the parts before it.
    func tidyEarly(_ request: TransformationRequest, for mine: Int) {
        let earlier = heldWork.answers.last?.answer
        let outcomes = ProvisionalOutcomes()
        let answer = Task { [cleaner = runningCleaner] in
            _ = await earlier?.value
            return await ProvisionalOutcomes.$current.withValue(outcomes) {
                await self.tidyEarly(request, with: cleaner, for: mine)
            }
        }
        heldWork.answers.append(EarlyAnswer(request: request, answer: answer, outcomes: outcomes))
    }

    /// One part tidied early, or nil when it has to be tidied after release.
    private func tidyEarly(
        _ request: TransformationRequest, with cleaner: any TranscriptCleaning, for mine: Int
    ) async -> TransformationResult? {
        guard !Task.isCancelled else { return nil }
        let answer = try? await withStageTimeout(StageTimeout.transformation, clock: clock) {
            try await cleaner.clean(request)
        }
        // This request spent the warm session, and the part after release wants one.
        if isHeld(mine) { await cleaner.reserveFinalPiece(request.situation) }
        if isStillRunning(mine), let index = heldWork.answers.firstIndex(where: { $0.request == request }) {
            heldWork.answers[index].isFinished = true
        }
        return answer ?? nil
    }

    /// What the tidier made of exactly this request while the key was held, waiting for it if it is under way.
    func earlyAnswer(
        to request: TransformationRequest, recording metrics: any MetricsRecording, for mine: Int
    ) async -> TransformationResult? {
        guard isStillRunning(mine), let asked = heldWork.answers.first(where: { $0.request == request })
        else { return nil }
        // A finished answer is taken however late it is; one still being written is waited for only until the deadline.
        let left =
            asked.isFinished
            ? StageTimeout.transformation : modelDeadline?.remaining ?? StageTimeout.transformation
        guard left > .zero else {
            heldWork.dropAnswers(except: [])
            return nil
        }
        let waited: TransformationResult?? = await metrics.measuring(
            .transformation, clock: clock, generation: mine
        ) {
            await withDeadline(left, clock: clock) { await asked.answer.value }
        }
        guard let answer = waited else {
            // The parts are tidied in order, so none after this one can be ready either.
            if isStillRunning(mine) { heldWork.dropAnswers(except: []) }
            return nil
        }
        // A part that failed early is tidied again and only that attempt is reported; a cancelled one is not reported.
        guard let answer, !wasCancelled(mine) else { return nil }
        await asked.outcomes.deliver()
        if let cleaning = answer.cleaning { keep(cleaning, for: mine) }
        return answer
    }

    /// The speech settled while the key was held, or none when the finished recording breaks off inside it.
    func takeHeldWork(for audio: AudioSamples, seeing: AppContext, generation mine: Int) async -> Recognised {
        guard let recognising = heldWork.recognising else { return Recognised() }
        heldWork.recognising = nil
        let recognised = await recognising.value
        guard isStillRunning(mine) else { return recognised }
        let edges = Set(recognised.windows.map(\.lowerBound) + [recognised.end])
        guard audio.discontinuities.allSatisfy({ $0 >= recognised.end || edges.contains($0) }) else {
            // The dictionary's budget is part spent on those words, so every window starts again from nothing.
            heldWork.cancel()
            missedPieces = 0
            cleaningRecords = []
            await resolveDictationContext(seeing, cleaner: runningCleaner, overrides: runningOverrides)
            return Recognised()
        }
        return recognised
    }
}
