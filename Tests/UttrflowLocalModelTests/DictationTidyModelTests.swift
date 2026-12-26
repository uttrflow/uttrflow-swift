// Tests that dictation loads the shared local model for itself, within limits, and never by downloading.

import Foundation
import Testing
import UttrflowAI
import UttrflowCore
import UttrflowTestSupport

@testable import UttrflowLocalModel
@testable import UttrflowPredict

private struct NotInstalled: Error {}

/// A model whose reload from disk lands at once, waits for the test, or fails, recording every step.
private actor DiskModel: ReleasableModel, CleanupModel {
    private(set) var steps: [String] = []
    private var isLoaded = false
    private let failsToLoad: Bool
    private let holdsLoads: Bool
    private var gate: CheckedContinuation<Void, Never>?
    /// Fires when a held load has begun.
    let loadHeld = Signal()

    init(failsToLoad: Bool = false, holdsLoads: Bool = false) {
        self.failsToLoad = failsToLoad
        self.holdsLoads = holdsLoads
    }

    func openGate() {
        gate?.resume()
        gate = nil
    }

    func prepare(onProgress: @escaping @Sendable (Double) -> Void) async throws {
        steps.append("download")
        isLoaded = true
    }

    func reload() async throws {
        steps.append("reload")
        if failsToLoad { throw NotInstalled() }
        if holdsLoads {
            await withCheckedContinuation {
                gate = $0
                loadHeld.fire()
            }
        }
        isLoaded = true
    }

    func release() async {
        steps.append("release")
        isLoaded = false
    }

    var isReady: Bool { isLoaded }

    func forgetPrefixIndex() {}
    func forgetEverything() async {}
    func completions(for typed: String, in situation: GenerationSituation) async throws -> [String] { [] }
    func logLikelihood(of candidate: String, following context: String) async -> Double? { nil }
    func confidence(ofGenerated line: String) async -> Double? { nil }

    func availability(for language: LanguageCode?) async -> TransformerAvailability {
        isLoaded ? .available : .unavailable(reason: .other("the local model is not loaded"))
    }

    func rewrite(
        _ text: String, instructions: String, kind: TransformerKind
    ) async throws(TransformationError) -> String { "tidied: \(text)" }
}

private let sixteenGigabytes: UInt64 = 16 * 1_073_741_824

@Suite("Dictation loads the local model for itself", .timeLimit(.minutes(1)))
struct DictationTidyModelTests {
    private func tidier(
        over holder: IdleReleasingModel<DiskModel>, memory: UInt64 = sixteenGigabytes,
        isInstalled: Bool = true
    ) -> DictationTidyModel<DiskModel> {
        DictationTidyModel(localTidier: holder, physicalMemory: memory, isInstalled: { isInstalled })
    }

    @Test("a dictation loads the weights from disk though nobody turned suggestions on, and never downloads")
    func loadsFromDisk() async throws {
        let inner = DiskModel()
        let tidier = tidier(over: IdleReleasingModel(model: inner, idleAfter: .seconds(600)))
        await tidier.warm(instructions: "")
        #expect(await tidier.availability(for: .english) == .available)
        #expect(await inner.steps == ["reload"])
        let prompt = ModelPrompt(rules: "", examples: [])
        #expect(try await tidier.rewrite("a", instructions: "", kind: .localModel) == "tidied: a")
        #expect(try await tidier.rewrite("a", prompt: prompt, kind: .localModel) == "tidied: a")
    }

    @Test("clean-up waits for a load under way, and gives up once the limit has passed since it began")
    func waitsWithinTheLimit() async throws {
        let clock = ManualClock()
        let inner = DiskModel(holdsLoads: true)
        let holder = IdleReleasingModel(model: inner, idleAfter: .seconds(600), clock: clock)
        let tidier = tidier(over: holder)
        await tidier.warm(instructions: "")
        try await arrival(of: inner.loadHeld.fired)
        clock.advance(by: DictationTidyModel<DiskModel>.loadLimit)
        #expect(await !tidier.availability(for: .english).isAvailable)
        await inner.openGate()
        await holder.pendingWork?.value
        #expect(await tidier.availability(for: .english) == .available)
        #expect(await inner.steps == ["reload"])
    }

    @Test("clean-up asked for during a load is answered by the load landing")
    func aLoadThatLandsAnswers() async throws {
        let inner = DiskModel(holdsLoads: true)
        let tidier = tidier(over: IdleReleasingModel(model: inner, idleAfter: .seconds(600)))
        let asked = Task { await tidier.availability(for: .english) }
        try await arrival(of: inner.loadHeld.fired)
        await inner.openGate()
        #expect(await asked.value == .available)
    }

    @Test("a model that is not on disk is unavailable, so the next engine answers")
    func missingWeightsFallThrough() async {
        let inner = DiskModel(failsToLoad: true)
        let tidier = tidier(over: IdleReleasingModel(model: inner, idleAfter: .seconds(600)))
        #expect(await !tidier.availability(for: .english).isAvailable)
        #expect(await inner.steps == ["reload"])
    }

    @Test("Hindi is left to the next engine without loading anything")
    func hindiIsWithheld() async {
        let inner = DiskModel()
        let tidier = tidier(over: IdleReleasingModel(model: inner, idleAfter: .seconds(600)))
        #expect(await tidier.availability(for: .hindi) == .unsupportedLanguage(.hindi))
        #expect(await tidier.status.availability(for: .hindi) == .unsupportedLanguage(.hindi))
        #expect(await inner.steps.isEmpty)
    }

    @Test("a Mac under 16 GB loads nothing for dictation, and uses the model suggestions loaded")
    func smallMacsLoadNothing() async throws {
        let inner = DiskModel()
        let holder = IdleReleasingModel(model: inner, idleAfter: .seconds(180))
        let tidier = tidier(over: holder, memory: sixteenGigabytes / 2)
        await tidier.warm(instructions: "")
        #expect(await !tidier.availability(for: .english).isAvailable)
        #expect(await !tidier.status.availability(for: .english).isAvailable)
        #expect(await inner.steps.isEmpty)
        try await holder.prepare(onProgress: { _ in })
        #expect(await tidier.availability(for: .english) == .available)
    }

    @Test("memory pressure frees the model, and dictation loads it again only once allowed")
    func pressureSetsItAside() async {
        let inner = DiskModel()
        let tidier = tidier(over: IdleReleasingModel(model: inner, idleAfter: .seconds(600)))
        #expect(await tidier.availability(for: .english) == .available)
        await tidier.setAside()
        await tidier.setAside()
        #expect(await !tidier.availability(for: .english).isAvailable)
        #expect(await inner.steps == ["reload", "release"])
        tidier.allowLoading()
        #expect(await tidier.availability(for: .english) == .available)
        #expect(await inner.steps == ["reload", "release", "reload"])
    }

    @Test("Settings asks whether the model could tidy without loading it")
    func statusLoadsNothing() async throws {
        let inner = DiskModel()
        let holder = IdleReleasingModel(model: inner, idleAfter: .seconds(600))
        #expect(await tidier(over: holder).status.availability(for: .english) == .available)
        #expect(
            await !tidier(over: holder, isInstalled: false).status.availability(for: .english).isAvailable)
        #expect(await inner.steps.isEmpty)
        let answer = try await tidier(over: holder).status.rewrite("a", instructions: "", kind: .localModel)
        #expect(answer == "tidied: a")
    }

    @Test("a model only dictation loaded is let go when no dictation asks for it in the window")
    func idleReleasesIt() async {
        let clock = ManualClock()
        let inner = DiskModel()
        let holder = IdleReleasingModel(model: inner, idleAfter: .seconds(600), clock: clock)
        #expect(await tidier(over: holder).availability(for: .english) == .available)
        #expect(await holder.releaseIfIdle(at: .seconds(599)))
        #expect(await !holder.releaseIfIdle(at: .seconds(600)))
        #expect(await inner.steps == ["reload", "release"])
    }

    @Test("a cache with no weights is not installed")
    func emptyCacheIsNotInstalled() {
        let empty = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        #expect(!LocalModel.gemma3.isInstalled(in: empty))
    }
}
