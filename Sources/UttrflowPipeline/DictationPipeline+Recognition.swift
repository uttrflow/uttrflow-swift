// Recognition: turning a recording's audio into words, and naming why when it cannot.
import UttrflowAI
import UttrflowCore

extension DictationPipeline {
    /// The windows recognised so far, in order, and what the next one is decoded after.
    struct Recognised: Sendable {
        var windows: [Range<Int>] = []
        var pieces: [HeardWindow] = []
        /// See `Docs/early-transcription.md`.
        var rolling: RollingContext?
        /// Where the audio not yet recognised begins, in samples.
        var end: Int { windows.last?.upperBound ?? 0 }
    }

    /// Recognises and corrects what was not settled while the key was held, window by window.
    func recognise(
        _ audio: AudioSamples, seeing: AppContext, recording tally: StageTally, for mine: Int
    ) async -> Recognition {
        var recognised = await takeHeldWork(for: audio, seeing: seeing, generation: mine)
        guard !wasCancelled(mine) else { return .abandoned }
        do {
            for range in windows(of: audio, from: recognised.end) {
                try await recognise(
                    AudioWindow(range, of: audio), after: &recognised, seeing: seeing, recording: tally,
                    for: mine)
                guard !wasCancelled(mine) else { return .abandoned }
            }
        } catch {
            return .failed(Self.failure(error, in: audio, speechEngineKind: (retrySpeech ?? speech).kind))
        }
        return .heard(recognised.pieces)
    }

    /// The windows of the recording after sample `start`.
    private func windows(of audio: AudioSamples, from start: Int) -> [Range<Int>] {
        let rest = start == 0 ? audio.samples : Array(audio.samples[min(start, audio.samples.count)...])
        let windows = windowing.windows(
            in: rest, sampleRate: audio.sampleRate, boundaries: audio.discontinuities.map { $0 - start })
        // Nothing at all still goes to the recogniser, whose refusal names the reason.
        if windows.isEmpty, start == 0 { return [audio.samples.indices] }
        return windows.map { $0.lowerBound + start..<$0.upperBound + start }
    }

    /// Recognises and corrects one window after those in `recognised`, and adds it to them.
    private func recognise(
        _ window: AudioWindow, after recognised: inout Recognised, seeing: AppContext,
        recording tally: StageTally, for mine: Int
    ) async throws {
        let heard = try await transcribe(
            window, biasedTowards: await vocabulary(mine, seeing: seeing), after: recognised.rolling,
            recording: tally, for: mine)
        guard !wasCancelled(mine) else { return }
        guard let heard else { return recognised.windows.append(window.range) }
        await keep(heard, of: window, after: &recognised, seeing: seeing, recording: tally, for: mine)
    }

    /// Corrects the words of one window and adds them to those in `recognised`.
    func keep(
        _ heard: Transcription, of window: AudioWindow, after recognised: inout Recognised,
        seeing: AppContext, recording metrics: any MetricsRecording = NoOpMetricsRecorder(), for mine: Int
    ) async {
        recognised.windows.append(window.range)
        // The account says when a decode had no help from the person's own words.
        if heard.conditioning != .available { keep(.decoded(heard.conditioning), for: mine) }
        let edges = VoiceActivity.edgeSilence(in: window.audio.samples, sampleRate: window.audio.sampleRate)
        // The quiet either side of the words is what a seam's pause is made of.
        let surrounded = edges.map { heard.surrounded(by: $0.leading, and: $0.trailing) } ?? heard
        let corrected = await correct(surrounded, seeing: seeing, recording: metrics, for: mine)
        recognised.rolling = RollingContext.carried(
            after: corrected, heard: surrounded, following: recognised.rolling
        ).after(recognised.rolling)
        recognised.pieces.append(HeardWindow(heard: surrounded, corrected: corrected, span: window.span))
    }

    /// Recognises one window of the audio, answering `nil` when nothing was said in it; speech with no words is decoded twice.
    func transcribe(
        _ window: AudioWindow, biasedTowards words: [String],
        after rolling: RollingContext?, recording metrics: any MetricsRecording, for mine: Int
    ) async throws -> Transcription? {
        let (slice, whole) = (window.audio, window.isWhole)
        var heard = try await decode(
            slice, whole: whole, biasedTowards: words, after: rolling, under: .same, recording: metrics,
            generation: mine)
        // The second decode goes without the prompt and its bias, which are the inputs a retry can change.
        if case .missed = heard {
            let retrying = UttrflowCore.stopwatch(from: clock)
            heard = try await decode(
                slice, whole: whole, biasedTowards: words, after: rolling, under: .none, recording: metrics,
                generation: mine)
            // The second decode is this piece's retry; what it already names, such as fallbacks, is left out.
            if case .words(let transcription) = heard {
                let spent = retrying().inSeconds - transcription.effort.namedSeconds
                heard = .words(transcription.spending(DecodeEffort(retrySeconds: max(0, spent))))
            }
        }
        switch heard {
        case .words(let transcription):
            // Kept beside the timing, since a re-decode is most of what a long transcription time is.
            await metrics.recordDecoding(transcription.effort)
            await metrics.recordReliability(transcription.segments.compactMap(\.reliability))
            return transcription
        case .nothing:
            return nil
        case .missed:
            // Alone, a miss fails; otherwise the rest still go in.
            guard !whole else { throw SpeechEngineError.speechWithoutWords }
            missedPieces += 1
            return nil
        }
    }

    /// One decode of a slice, telling words, silence and speech that produced no words apart.
    func decode(
        _ slice: AudioSamples, whole: Bool, biasedTowards words: [String], after rolling: RollingContext?,
        under bias: DecodeBias,
        recording metrics: any MetricsRecording, generation mine: Int
    ) async throws -> Heard {
        // The default profile detects each piece; a Hindi-only profile pins each piece to Hindi. See `Docs/speech-engines.md`.
        let policy = dictationContext?.listening ?? ListeningLanguages(profile: runningProfile)
        let language = policy.hint(afterFirstPiece: nil)
        // The previous piece, else the dictation's one caret read. See `Docs/early-transcription.md`.
        let preceding = rolling?.text ?? dictationContext?.situation.recognitionContext
        let speaks = VoiceActivity.speechRange(in: slice.samples, sampleRate: slice.sampleRate) != nil
        let speech = retrySpeech ?? speech
        // Waits for a load under its own limit, since a compile outlasts the recognition limit. See `Docs/startup.md`.
        if !isReady {
            let wasLoading = isLoading
            let waited = UttrflowCore.stopwatch(from: clock)
            guard try await loadWithinLimit(speech) == nil else { throw SpeechEngineError.recogniserTimedOut }
            // A load that ends while the key is held keeps nobody waiting for their words.
            if !isHeld(mine), wasLoading || waited() >= SpeechModelLoad.estimateAfter { waitedForLoad = true }
        }
        let heard = try await metrics.measuringInTime(
            .transcription, clock: clock, generation: mine
        ) {
            try await withStageTimeout(StageTimeout.transcription(of: slice.duration), clock: clock) {
                [speech] () async throws -> Heard in
                do {
                    let transcription = try await speech.transcribe(
                        slice,
                        options: bias.options(
                            TranscriptionOptions(
                                languageHint: language, vocabulary: words, precedingText: preceding)))
                    await metrics.recordVocabularyPrompt(transcription.vocabularyPrompt)
                    await metrics.recordConditioning(transcription.conditioning)
                    // A piece mostly in a script neither language is written in is a recognition failure, not words.
                    if transcription.isBlank || LatinScript.isMostlyUntranscribedScript(transcription.text) {
                        return speaks ? Heard.missed : Heard.nothing
                    }
                    return Heard.words(transcription)
                } catch SpeechEngineError.audioTooShort {
                    // Alone, a hold too brief to transcribe says so, since the fix is to hold longer.
                    guard !whole else { throw SpeechEngineError.audioTooShort }
                    return speaks ? Heard.missed : Heard.nothing
                } catch SpeechEngineError.nothingHeard {
                    if speaks { return Heard.missed }
                    // Only when there is nothing else: alone, silence is refused below.
                    guard !whole else { throw SpeechEngineError.nothingHeard }
                    return Heard.nothing
                }
            }
        }
        // Busy for ever is what refuses every later dictation. See `Docs/stuck-recording.md`.
        guard let heard else {
            throw SpeechEngineError.recogniserTimedOut
        }
        isReady = true
        return heard
    }

    /// A recognition failure, where silence a refusal names reads the same as silence found in blank windows.
    private static func failure(
        _ error: any Error, in audio: AudioSamples, speechEngineKind kind: SpeechEngineKind
    ) -> DictationFailure {
        switch error as? SpeechEngineError {
        case .nothingHeard?: silence(.nothingHeard, in: audio)
        case .speechWithoutWords?: silence(.speechWithoutWords, in: audio)
        default: DictationFailure(error, speechEngineKind: kind)
        }
    }

    /// Silence is not a recogniser fault, so it names no engine; a recording of digital zeros is a muted input.
    static func silence(_ heard: SpeechEngineError, in audio: AudioSamples) -> DictationFailure {
        DictationFailure(heard == .nothingHeard && audio.carriesNoSignal ? SpeechEngineError.noSignal : heard)
    }

    /// Times the wait since key-up, names its cause against the last dictations, and records both.
    func timeWait(recorded tally: StageTally) async -> SlowDictationCause? {
        guard let waited = sinceRelease?() else { return nil }
        sinceRelease = nil
        let screenReads = max(.zero, self.screenReads.cost.duration - readsBeforeRelease)
        let wait = DictationWait(
            wait: waited, stages: await tally.measurements, decoding: await tally.efforts,
            screenReads: screenReads, tidyColdStart: await tally.tidyColdStart)
        let timed = waits.classify(wait)
        await metrics.recordWait(timed)
        return timed.cause
    }
}

/// One window of a recording, cut out of it.
struct AudioWindow: Sendable {
    let audio: AudioSamples
    /// Where the window stands in the recording, in samples.
    let range: Range<Int>
    /// Whether the window is the whole recording, so a refusal of it is a refusal of the dictation.
    let isWhole: Bool

    init(_ range: Range<Int>, of recording: AudioSamples) {
        isWhole = range == recording.samples.indices
        // Reuse the full recording when this window already covers it.
        audio =
            isWhole
            ? recording
            : AudioSamples(samples: Array(recording.samples[range]), sampleRate: recording.sampleRate)
                ?? .empty
        self.range = range
    }

    /// The window of `held`, audio read from sample `start` of a recording that is still going.
    init(_ range: Range<Int>, of held: AudioSamples, from start: Int) {
        audio = AudioSamples(samples: Array(held.samples[range]), sampleRate: held.sampleRate) ?? .empty
        self.range = range.lowerBound + start..<range.upperBound + start
        isWhole = false
    }

    /// The window's first `count` samples.
    func prefix(_ count: Int) -> AudioWindow {
        AudioWindow(0..<min(count, range.count), of: audio, from: range.lowerBound)
    }

    /// Where the window stands in the recording, in time.
    var span: Range<Duration> {
        let at = { (sample: Int) in Duration.seconds(Double(sample) / Double(audio.sampleRate)) }
        return at(range.lowerBound)..<at(range.upperBound)
    }
}
