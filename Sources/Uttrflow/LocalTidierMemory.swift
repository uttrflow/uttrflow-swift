// Gives back the memory dictation takes for the local tidier, and lets a dictation take it again after calm.

import UttrflowAI

/// The local tidier's own memory pressure, kept whether or not suggestions is on.
@MainActor
final class LocalTidierMemory {
    /// Answers for the tidier in Settings and Diagnostics without loading it.
    let status: any CleanupModel
    private let setAside: @Sendable () async -> Void
    private let allowLoading: @Sendable () -> Void
    private var pressure = ModelMemoryPressure()
    private var calm: Task<Void, Never>?

    /// `setAside` releases the weights and keeps dictation from loading them; `allowLoading` lets the next dictation load them.
    init(
        status: any CleanupModel, setAside: @escaping @Sendable () async -> Void,
        allowLoading: @escaping @Sendable () -> Void
    ) {
        self.status = status
        self.setAside = setAside
        self.allowLoading = allowLoading
    }

    /// Frees the weights dictation loaded for itself, which no suggestions switch would release.
    func pressed() {
        calm?.cancel()
        calm = nil
        pressure.released(at: .now)
        Task { [setAside] in await setAside() }
    }

    /// Lets a dictation load the weights again once memory stays calm, for at least as long as `suggestionsWait`.
    func calmed(
        suggestionsWait: Duration, waitForCalm: @escaping @Sendable (Duration) async throws -> Void
    ) {
        guard pressure.isReleased, calm == nil else { return }
        let wait = max(pressure.wait, suggestionsWait)
        calm = Task { [weak self] in
            try? await waitForCalm(wait)
            guard !Task.isCancelled, let self else { return }
            pressure.reloaded(at: .now)
            calm = nil
            allowLoading()
        }
    }
}
