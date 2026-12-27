// Reads what has been said while the key is still held, and settles the sentences two readings agree on. See `Docs/early-transcription.md`.
import UttrflowAI
import UttrflowCore

/// How often the open audio is read while the key is held.
package struct ReadingPace: Sendable {
    /// The least open audio worth a reading.
    let least: Duration
    let shortestRest: Duration
    /// How many times as long as a reading the rest after it is, so that a slow Mac reads less often.
    let restPerReading: Int

    static let standard = ReadingPace(least: .seconds(4), shortestRest: .seconds(1.5), restPerReading: 2)
    /// One reading straight after another, for audio that arrives as fast as it is read.
    package static let unbroken = ReadingPace(
        least: .seconds(4), shortestRest: .milliseconds(1), restPerReading: 0)
}

extension DictationPipeline {
    /// Reads at another pace than a dictation's own.
    package func read(at pace: ReadingPace) { readingPace = pace }

    /// Whether the key that began the dictation at `mine` is still down.
    func isHeld(_ mine: Int) -> Bool {
        state == .recording && !hasTurn && isStillRunning(mine)
    }

    /// Reads the open audio again and again until the key comes up, settling each sentence once a later reading confirms it.
    func recogniseWhileHeld(_ mine: Int) async -> Recognised {
        var recognised = Recognised()
        // The words are biased and corrected against the dictation's one screen read, so it comes first.
        await keyDown.task?.value
        guard isHeld(mine), let seeing = keyDown.context else { return recognised }
        var before: [String] = []
        while isHeld(mine) {
            let heard = await capture.capturedSoFar(from: recognised.end)
            guard isHeld(mine) else { break }
            // A stretch the microphone has left is complete, so it is read alone and settled whole.
            let edge = heard.discontinuities.filter { $0 > 0 && $0 < heard.samples.count }.min()
            let open = AudioWindow(0..<(edge ?? heard.samples.count), of: heard, from: recognised.end)
            guard edge != nil || heard.duration >= readingPace.least else {
                await pause(for: max(.milliseconds(200), readingPace.least - heard.duration))
                continue
            }
            let spent = UttrflowCore.stopwatch(from: clock)
            let reading = await read(open, after: recognised.rolling, seeing: seeing, for: mine)
            guard isHeld(mine) else { break }
            before = await settle(
                reading, of: open, isComplete: edge != nil, agreeingWith: before, after: &recognised,
                seeing: seeing, for: mine)
            await pause(for: max(readingPace.shortestRest, spent() * readingPace.restPerReading))
        }
        return recognised
    }

    /// Settles what the reading confirms, and answers the words left open, for the next reading to confirm.
    private func settle(
        _ reading: HeardWindow?, of open: AudioWindow, isComplete: Bool, agreeingWith before: [String],
        after recognised: inout Recognised, seeing: AppContext, for mine: Int
    ) async -> [String] {
        guard let heard = reading?.heard else {
            // Silence is passed over but for its end, where a word may be starting.
            let kept = isComplete ? 0 : min(open.range.count, open.audio.sampleRate / 2)
            if VoiceActivity.speechRange(in: open.audio.samples, sampleRate: open.audio.sampleRate) == nil {
                recognised.windows.append(open.range.lowerBound..<open.range.upperBound - kept)
            }
            return []
        }
        let settled =
            isComplete
            ? SettledSpeech(words: heard.text.spokenWordCount, samples: open.range.count)
            : SettledSpeech(in: heard, agreeingWith: before, of: open.audio)
        guard let settled else { return heard.text.spokenWords.map(String.init) }
        let said = heard.split(afterWord: settled.words)
        let window = open.prefix(settled.samples)
        await keep(said.before, of: window, after: &recognised, seeing: seeing, for: mine)
        guard isHeld(mine) else { return [] }
        tidyFinishedParts(of: recognised.pieces, before: said.after, at: window.span.upperBound, seeing: seeing, for: mine)
        return said.after.text.spokenWords.map(String.init)
    }

    /// The words of the open audio as far as they can be read now; nothing of them is counted or kept.
    private func read(
        _ window: AudioWindow, after rolling: RollingContext?, seeing: AppContext, for mine: Int
    ) async -> HeardWindow? {
        let words = await vocabulary(mine, seeing: seeing)
        let reading = Task { () -> HeardWindow? in
            guard
                case .words(let heard)? = try? await self.decode(
                    window.audio, whole: false, biasedTowards: words, after: rolling, under: .same,
                    recording: NoOpMetricsRecorder(), generation: mine)
            else { return nil }
            return HeardWindow(heard: heard, corrected: .unchanged(heard.text), span: window.span)
        }
        heldWork.reading = reading
        return await reading.value
    }

    /// Waits until the audio is worth another look, or the key comes up.
    private func pause(for rest: Duration) async {
        let pause = Task { [clock] in _ = try? await clock.sleep(for: rest) }
        heldWork.pause = pause
        await pause.value
    }

    /// Asks the tidier for each part that ends in settled words, by the request the release makes for it.
    private func tidyFinishedParts(
        of pieces: [HeardWindow], before open: Transcription, at place: Duration, seeing appContext: AppContext,
        for mine: Int
    ) {
        guard layers.isOn(.formatting) else { return }
        let (situation, _) = tidyingFrame(seeing: appContext)
        let formatter = DestinationFormatter.standard(for: situation)
        // The open words show how the settled ones end, and are never tidied themselves.
        let next = HeardWindow(heard: open, corrected: .unchanged(open.text), span: place..<place)
        let spoken = PieceJoiner.whole(pieces + [next], under: formatter, going: situation).spoken
        let settled = spoken.text.spokenWordCount - open.text.spokenWordCount
        let requests = partRequests(of: spoken, seeing: appContext) { [textParts] words in
            let finished = textParts.finished(in: words).filter { $0.upperBound <= settled }
            return finished + [(finished.last?.upperBound ?? 0)..<words.count]
        }
        for request in requests.dropLast() where !heldWork.answers.contains(where: { $0.request == request }) {
            tidyEarly(request, for: mine)
        }
    }
}
