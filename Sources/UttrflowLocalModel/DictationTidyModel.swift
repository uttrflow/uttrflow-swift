// Lets dictation load the app's one local model for itself, whether or not AI suggestions is on.

import Synchronization
public import UttrflowAI
public import UttrflowCore
public import UttrflowPredict

/// Tidies dictation with the model suggestions share, loading it from disk when a dictation starts. See `Docs/core-engine-kinds.md`.
public final class DictationTidyModel<Model: ReleasableModel & CleanupModel>: CleanupModel {
    /// How long after a load began clean-up still waits for it, about twice the slowest load in `Docs/performance-suggestions.md`.
    static var loadLimit: Duration { .seconds(8) }

    /// The languages left to the next engine, where the rules beat this model. See `Docs/bakeoff.md`.
    static var withheld: Set<LanguageCode> { [.hindi] }

    private let holder: IdleReleasingModel<Model>
    private let hasRoom: Bool
    private let isInstalled: @Sendable () -> Bool
    /// Whether memory pressure has set the model aside, so no dictation loads it until calm is reported.
    private let isSetAside = Mutex(false)

    /// Shares `localTidier` with suggestions; `physicalMemory` in bytes decides whether a dictation may load it, `isInstalled` reads the disk.
    public init(
        localTidier: IdleReleasingModel<Model>, physicalMemory: UInt64,
        isInstalled: @escaping @Sendable () -> Bool
    ) {
        holder = localTidier
        hasRoom = IdleRelease.isRoomy(physicalMemory: physicalMemory)
        self.isInstalled = isInstalled
    }

    /// Whether a dictation may load the weights itself now.
    private var mayLoad: Bool { hasRoom && !isSetAside.withLock { $0 } }

    /// Waits for the weights within the limit, starting their load when nothing has; never a download.
    public func availability(for language: LanguageCode?) async -> TransformerAvailability {
        if let language, Self.withheld.contains(language) { return .unsupportedLanguage(language) }
        if mayLoad { await holder.loadForDictation() }
        guard await holder.isLoaded(within: Self.loadLimit) else {
            return .unavailable(reason: .other("the local model is not loaded"))
        }
        return await holder.model.availability(for: language)
    }

    /// Starts the load as the dictation starts, so it runs while the person speaks.
    public func warm(instructions: String) async {
        if mayLoad { await holder.loadForDictation() }
    }

    public func rewrite(
        _ text: String, instructions: String, kind: TransformerKind
    ) async throws(TransformationError) -> String {
        try await holder.model.rewrite(text, instructions: instructions, kind: kind)
    }

    public func rewrite(
        _ text: String, prompt: ModelPrompt, kind: TransformerKind
    ) async throws(TransformationError) -> String {
        try await holder.model.rewrite(text, prompt: prompt, kind: kind)
    }

    /// Lets the weights go for memory pressure and keeps dictation from loading them again.
    public func setAside() async {
        isSetAside.withLock { $0 = true }
        await holder.releaseIfHeld()
    }

    /// Lets the next dictation load the weights again, once memory has stayed calm.
    public func allowLoading() {
        isSetAside.withLock { $0 = false }
    }

    /// What Settings and Diagnostics ask, which never loads the model or waits for it.
    public var status: any CleanupModel { Status(tidier: self) }

    /// Answers whether the next dictation could use the model.
    private struct Status: CleanupModel {
        let tidier: DictationTidyModel

        func availability(for language: LanguageCode?) async -> TransformerAvailability {
            if let language, withheld.contains(language) { return .unsupportedLanguage(language) }
            let loaded = await tidier.holder.model.availability(for: language)
            guard !loaded.isAvailable, tidier.mayLoad, tidier.isInstalled() else { return loaded }
            return .available
        }

        func rewrite(
            _ text: String, instructions: String, kind: TransformerKind
        ) async throws(TransformationError) -> String {
            try await tidier.rewrite(text, instructions: instructions, kind: kind)
        }
    }
}
