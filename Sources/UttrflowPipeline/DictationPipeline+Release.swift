// The one path from a finished recording to its words, shared by a release and a retry. See `Docs/pipeline.md`.
import UttrflowCore

extension DictationPipeline {
    func process(_ audio: AudioSamples, _ mine: Int, delivery: Delivery) async {
        // Checked before the state moves, so an abandoned run never overwrites the rest a cancel sets.
        guard !wasCancelled(mine) else { return }
        if state != .transcribing { transition(to: .transcribing) }
        if let quality = CaptureQuality.measure(
            samples: audio.samples, sampleRate: audio.sampleRate, gaps: audio.gaps,
            chosenInputMissing: audio.chosenInputMissing)
        {
            inputTooLoud = InputTooLoud.isTooLoud(clippedFraction: quality.clippedFraction)
            await metrics.recordCaptureQuality(quality)
        }
        // A retried copy is waited for by nobody at a caret, so no tail budget holds it.
        tail = delivery == .copy ? nil : (mine, tailAllowance ?? StageTimeout.tail(of: audio.duration), .zero)

        guard let seeing = await screenAtRelease(for: delivery, generation: mine) else { return }
        let tally = StageTally()
        var windows = windowing.windows(
            in: audio.samples, sampleRate: audio.sampleRate, boundaries: audio.discontinuities)
        // Nothing at all still goes to the recogniser, whose refusal names the reason.
        if windows.isEmpty { windows = [audio.samples.indices] }
        switch await recognise(audio, windows, seeing: seeing, recording: tally, for: mine) {
        case .failed(let failure):
            await tally.report(to: metrics)
            guard !wasCancelled(mine) else { return }
            await fail(failure)
        case .abandoned:
            return
        case .heard(let pieces):
            guard !wasCancelled(mine) else { return }
            await tally.report(to: metrics)
            await deliver(pieces, from: audio, read: seeing, recording: tally, delivery: delivery, for: mine)
        }
    }

    /// How recognising a dictation ended; an exit that is not one of these does not compile.
    enum Recognition {
        case heard([Piece])
        case failed(DictationFailure)
        case abandoned
    }
}
