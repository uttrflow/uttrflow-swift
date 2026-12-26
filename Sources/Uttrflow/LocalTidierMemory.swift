/// How the app takes the local tidier's memory back under pressure, and lets a dictation load it again.
struct LocalTidierMemory: Sendable {
    /// Releases the weights and keeps dictation from loading them.
    let setAside: @Sendable () async -> Void
    /// Lets the next dictation load them.
    let allowLoading: @Sendable () -> Void
}
