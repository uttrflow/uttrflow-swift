// Recognises and tidies what is already finished while the key is still held. See `Docs/early-transcription.md`.
import UttrflowAI
import UttrflowCore

extension DictationPipeline {
    /// The words worked out while the key is held; none is shown, and a cancel drops them all.
    struct HeldWork {
        var recognising: Task<Recognised, Never>?
        /// The wait for more audio, cut short when the key comes up.
        var pause: Task<Void, Never>?
        /// The parts asked of the tidier early, in order.
        var answers: [EarlyAnswer] = []
        /// What the decodes cost, kept apart from the stages the person waits for.
        var tally = StageTally()

        mutating func cancel() {
            recognising?.cancel()
            pause?.cancel()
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

    /// The shortest wait between two looks at the audio of a held key.
    static let heldPause = Duration.milliseconds(500)

    /// Whether the key that began the dictation at `mine` is still down.
    func isHeld(_ mine: Int) -> Bool {
        state == .recording && !hasTurn && isStillRunning(mine)
    }

    /// Recognises each window whose cut no later audio can move, until the key comes up.
    func recogniseWhileHeld(_ mine: Int) async -> Recognised {
        var recognised = Recognised()
        // The words are biased and corrected against the dictation's one screen read, so it comes first.
        await keyDown.task?.value
        guard isHeld(mine), let seeing = keyDown.context else { return recognised }
        let tally = heldWork.tally
        var start = 0
        while isHeld(mine) {
            let audio = await capture.capturedSoFar(from: start)
            guard isHeld(mine) else { break }
            guard
                let range = windowing.settledWindow(
                    in: audio.samples, sampleRate: audio.sampleRate, boundaries: audio.discontinuities)
            else {
                await pause(afterHearing: audio.duration)
                continue
            }
            do {
                try await recognise(
                    AudioWindow(range, of: audio, from: start), after: &recognised, seeing: seeing,
                    recording: tally, for: mine)
            } catch {
                // While the key is still down the release has time to try the window again.
                if !isHeld(mine) { recognised.failure = error }
                break
            }
            start += range.upperBound
            tidyFinishedParts(of: recognised.pieces, seeing: seeing, for: mine)
        }
        return recognised
    }

    /// Waits until a window could have settled, or the key comes up.
    private func pause(afterHearing heard: Duration) async {
        let full = Duration.seconds(windowing.maximumLength + windowing.minimumSpeech)
        let pause = Task { [clock] in _ = try? await clock.sleep(for: max(Self.heldPause, full - heard)) }
        heldWork.pause = pause
        await pause.value
    }

    /// Asks the tidier for each part that has ended, by the request the release makes for it.
    private func tidyFinishedParts(of pieces: [HeardWindow], seeing appContext: AppContext, for mine: Int) {
        guard isHeld(mine), layers.isOn(.formatting) else { return }
        let (situation, _) = tidyingFrame(seeing: appContext)
        let spoken = PieceJoiner.whole(
            pieces, under: DestinationFormatter.standard(for: situation), going: situation
        ).spoken
        let requests = partRequests(of: spoken, seeing: appContext) { words in
            let finished = TextParts.finished(in: words)
            return finished + [(finished.last?.upperBound ?? 0)..<words.count]
        }
        for request in requests.dropLast() where !heldWork.answers.contains(where: { $0.request == request })
        {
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

    /// The windows recognised while the key was held, or none when the finished recording is cut in other places.
    func takeHeldWork(
        for windows: [Range<Int>], seeing: AppContext, recording tally: StageTally, generation mine: Int
    ) async -> Recognised {
        guard let recognising = heldWork.recognising else { return Recognised() }
        heldWork.recognising = nil
        let early = heldWork.tally
        let recognised = await tally.measuring(.transcription, clock: clock, generation: mine) {
            await recognising.value
        }
        guard isStillRunning(mine) else { return recognised }
        guard windows.starts(with: recognised.windows) else {
            // The dictionary's budget is part spent on those windows, so every window starts again from nothing.
            heldWork.cancel()
            missedPieces = 0
            cleaningRecords = []
            await resolveDictationContext(seeing, cleaner: runningCleaner, overrides: runningOverrides)
            return Recognised()
        }
        await early.reportDecoding(to: metrics)
        return recognised
    }
}
