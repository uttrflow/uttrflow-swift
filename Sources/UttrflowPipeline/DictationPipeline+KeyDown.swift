// What key-down starts and the release pass takes over. See `Docs/early-transcription.md`.
import UttrflowCore

extension DictationPipeline {
    /// The work under way since key-down, beside the main sequence rather than in it.
    struct KeyDownWork {
        /// Reads the screen, then ranks the words and warms the tidier for it.
        var task: Task<Void, Never>?
        /// The screen that read found, once it has settled.
        var context: AppContext?
        /// A microphone opened while a modifier press settles, before it belongs to a dictation.
        var pendingCapture: Task<Void, Never>?
        var pendingCaptureElapsed: (@Sendable () -> Duration)?
        /// Text from an unconfirmed paste, checked at the caret before another dictation starts.
        var pendingInsertion: String?
        var readsSettled = 0

        /// Stops the screen read and drops what it found.
        mutating func cancel() {
            task?.cancel()
            task = nil
            context = nil
        }
    }

    /// Resolves the screen, vocabulary, language policy and initial warm session once for this dictation.
    func beginKeyDownWork(_ mine: Int) {
        recordingFieldKind = nil
        forgetTheLastAttempt()
        keyDown.context = nil
        keyDown.task = Task { [cleaner = runningCleaner, overrides = runningOverrides] in
            let seeing = await self.keyDownContextRead(mine)
            guard self.isStillRunning(mine) else { return }
            await self.resolveDictationContext(seeing, cleaner: cleaner, overrides: overrides)
        }
        heldWork.recognising = Task { await self.recogniseWhileHeld(mine) }
    }

    /// The screen this dictation is judged against, resolved now if key-down did not; `nil` once it is abandoned.
    func screenAtRelease(for delivery: Delivery, generation mine: Int) async -> AppContext? {
        // A read still under way is stopped, so a stuck app does not hold the words.
        keyDown.task?.cancel()
        await keyDown.task?.value
        guard isStillRunning(mine) else { return nil }
        let read = keyDown.context
        keyDown.cancel()
        let seeing = if let read { read } else { await contextFor(delivery) }
        if dictationContext == nil {
            await resolveDictationContext(seeing, cleaner: runningCleaner, overrides: runningOverrides)
        }
        return isStillRunning(mine) ? seeing : nil
    }
}
