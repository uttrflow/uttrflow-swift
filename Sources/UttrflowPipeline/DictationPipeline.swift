// The whole product in one actor: from the key going down to the text landing.
import UttrflowAI
public import UttrflowCore
import struct Foundation.UUID

/// Speak, and the words appear where you were typing. See `Docs/pipeline.md`.
public actor DictationPipeline {
    let capture: any AudioCaptureEngine
    let speech: any SpeechEngine
    /// The engine a retry asked for in place of `speech`, for that one retry only.
    var retrySpeech: (any SpeechEngine)?
    /// A `var` so a clean-up step switched off takes effect on the next dictation rather than the next launch.
    private var cleaner: any TranscriptCleaning
    let context: any ContextEngine
    /// The dictation's words, ranked against its initial screen; a closure so speech stays out of here.
    let speechWords: @Sendable (AppContext) async -> [String]
    let inserter: any TextInserting
    let corrector: any WordCorrecting
    let snippets: any SnippetExpanding
    let learner: any DictationLearning
    let consent: any LearningConsent
    let vocabulary: any VocabularyLearning
    /// The spelling the user prefers for each listed word, read once per join.
    let spellings: @Sendable () async -> [String: String]
    let metrics: any MetricsRecording
    /// Which quality layers run; a layer that is off leaves its stage's input as it came.
    let layers: QualityLayers
    /// Where the account of what the clean-up steps did to each dictation goes.
    private let cleaningRecorder: any CleaningRecording
    /// The apps the user has told Uttrflow to treat as somewhere other than the table says.
    private var destinationOverrides: DestinationOverrides
    /// The tidier, overrides and languages this dictation began with, so a change made while speaking lands on the next one.
    private var inUse:
        (cleaner: any TranscriptCleaning, overrides: DestinationOverrides, profile: UserProfile)?
    var dictationContext: DictationContext?
    private var nextFormat: AdapterMode?
    let recordings: any RecordingKeeper
    /// Where a retried dictation's words go, since the field they were meant for is gone.
    let clipboard: any TextInserting
    let clock: any Clock<Duration>
    private var profile: UserProfile
    /// How a finished recording is cut into pieces the recogniser can hold.
    let windowing: SpeechWindowing

    var state: DictationState = .idle
    nonisolated let observers = RevisionedStateObservers()

    /// Counts dictations, so a cancel can name the one it abandoned.
    var generation = 0
    /// How long the optional stages after key-up may take together, in place of `StageTimeout.tail(of:)`.
    let tailAllowance: Duration?
    /// What the optional stages of the dictation that began at `generation` may take from key-up, and have taken.
    var tail: (generation: Int, allowance: Duration, spent: Duration)?
    private var cancelledGeneration: Int?

    /// Held across every await before the state shows a dictation's next step, so no second entry slips in.
    var hasTurn = false

    /// How long `prepare()` waits for the speech model before calling the load failed.
    let speechLoadLimit: Duration
    /// How many loads are running, since a switch can begin one before the last has ended.
    var loadsUnderWay = 0

    /// Reads how long the microphone has been open, closing over the injected clock.
    var stopwatch: (() -> Duration)?
    var spokenFor: Duration?
    /// Reads how long ago the key came up, so the wait it costs the user is timed; `nil` for a retry.
    var sinceRelease: (() -> Duration)?
    /// When the language models stop being waited for after key-up; `nil` for a retry, which nobody waits at a caret for.
    var modelDeadline: Deadline?
    /// The screen-read time spent before key-up, which the wait after it does not include.
    var readsBeforeRelease: Duration = .zero
    /// The last dictations' waits, which name the cause of each slow one.
    var waits = DictationWaits()

    /// The application named by the context read during tidying, before the user moved on.
    var insertedInto: String?
    var insertedIntoIdentifier: String?
    /// The application the words were meant for when a copy replaced the insertion, so History's list still applies.
    var meantForIdentifier: String?
    /// Whether the screen read found a field that hides what is typed, so nothing of this dictation is kept.
    var destinationIsSecure = false
    /// Whether any read of this dictation found a private-browsing window, so nothing of it is learnt; no read clears it.
    var destinationIsPrivate = false
    /// What the kept recording was last told about its destination, so a later private finding can be added to it.
    var recordedFacts: (destination: AppContext, fieldKind: Destination, id: UUID)?

    /// The kept audio of the dictation under way, deleted or left for a retry as it ends.
    var openRecording: UUID?
    /// A cancelled recording offered for Restore, and the wait that deletes it when the window closes.
    var restorable: (id: UUID, expiry: Task<Void, Never>)?

    /// A recording cancelled at least this long is said to be discarded and kept for Restore. See Docs/recordings.md.
    public static let restoreThreshold: Duration = .seconds(5)
    /// How long a cancelled recording can be restored before it is deleted.
    public static let restoreWindow: Duration = .seconds(60)
    /// Destination facts read for audio kept for a retry.
    var recordingDestination: AppContext?
    /// Whether this dictation's words waited for a load, long enough that the person may have moved on.
    var waitedForLoad = false
    /// The formatter destination read for that recording, retained even if app rules later change.
    var recordingFieldKind: Destination?

    /// What key-down starts, taken over by the release pass.
    var keyDown = KeyDownWork()
    /// The words finished while the key is held, taken over by the release pass.
    var heldWork = HeldWork()
    /// The last learning and counting queued behind a dictation's insertion; the next queues after it.
    var postInsertion: Task<Void, Never>?
    /// What reading the screen has cost the dictation under way, and its latest reading.
    var screenReads = DictationScreenReads()
    /// How many early screen reads have come back and been kept or dropped, so a test can wait for the last one.
    var earlyReadsSettled: Int { keyDown.readsSettled }
    /// Ranked once per dictation, against the screen it began on, and given to every piece.
    var dictationWords: [String]?
    /// Pieces of this dictation that held speech and decoded to no words twice, left out of what is inserted.
    var missedPieces = 0
    /// Whether the recording clipped past the point where accuracy falls.
    var inputTooLoud = false

    /// The settings and screen resolved at the start of a dictation and shared by every piece.
    struct DictationContext: Sendable {
        let app: AppContext
        let situation: Situation
        var listening: ListeningLanguages
        let vocabulary: [String]
        let profile: UserProfile
        let corrector: any WordCorrecting
    }

    /// What the clean-up steps did to each piece of the dictation under way, reported as one when it ends.
    var cleaningRecords: [CleaningRecord] = []
    /// Runs what is said while the command key is held, in place of inserting it.
    let commands: EditCommandRegistry
    /// Where the next recording goes, set by the key that opens it and spent when it opens.
    var nextRoute: UtteranceRoute = .dictation
    /// Where the recording under way goes.
    var recordingRoute: UtteranceRoute = .dictation

    public init(
        capture: any AudioCaptureEngine,
        speech: any SpeechEngine,
        cleaner: any TranscriptCleaning,
        context: any ContextEngine,
        inserter: any TextInserting,
        speechWords: @escaping @Sendable (AppContext) async -> [String] = { _ in [] },
        corrector: any WordCorrecting = NoTextChanges(),
        snippets: any SnippetExpanding = NoTextChanges(),
        learner: any DictationLearning = NoTextChanges(),
        vocabulary: any VocabularyLearning = NoTextChanges(),
        spellings: @escaping @Sendable () async -> [String: String] = { [:] },
        consent: any LearningConsent = NothingAskedYet(),
        metrics: any MetricsRecording = NoOpMetricsRecorder(),
        cleaningRecorder: any CleaningRecording = NoOpCleaningRecorder(),
        destinationOverrides: DestinationOverrides = .none,
        recordings: any RecordingKeeper = RecordingsNotKept(),
        clipboard: (any TextInserting)? = nil,
        clock: any Clock<Duration> = ContinuousClock(),
        profile: UserProfile = .default,
        windowing: SpeechWindowing = .standard,
        speechLoadLimit: Duration = StageTimeout.speechModelLoad,
        tailAllowance: Duration? = nil,
        commands: EditCommandRegistry = EditCommandRegistry(),
        layers: QualityLayers = QualityLayers()
    ) {
        self.capture = capture
        self.speech = speech
        self.cleaner = cleaner
        self.context = context
        self.inserter = inserter
        self.speechWords = layers.isOn(.recogniserBias) ? speechWords : { @Sendable _ in [] }
        self.layers = layers
        self.corrector = corrector
        self.snippets = snippets
        self.learner = learner
        self.vocabulary = vocabulary
        self.spellings = spellings
        self.consent = consent
        self.metrics = metrics
        self.cleaningRecorder = cleaningRecorder
        self.destinationOverrides = destinationOverrides
        self.recordings = recordings
        self.clipboard = clipboard ?? inserter
        self.clock = clock
        self.profile = profile
        self.windowing = windowing
        self.speechLoadLimit = speechLoadLimit
        self.tailAllowance = tailAllowance
        self.commands = commands
    }

    /// Sends the next recording to `route`; every recording after it goes back to dictation.
    public func route(next route: UtteranceRoute) {
        nextRoute = route
    }

    /// Takes the user's clean-up choices as they stand now, for every dictation after this one.
    public func adopt(
        cleaner: any TranscriptCleaning, destinationOverrides: DestinationOverrides
    ) {
        self.cleaner = cleaner
        self.destinationOverrides = destinationOverrides
        // Nothing is being spoken, so nothing is owed the choices the last dictation ran under.
        if !isBusy { inUse = nil }
    }

    /// Sends the next dictation, and only that one, out as typed (`prose`) or as formatted (`auto`); nil takes the choice back.
    func format(next mode: AdapterMode?) {
        nextFormat = mode
    }

    /// The choice waiting for the next dictation, or nil when none is, for the panel to show.
    var pendingFormat: AdapterMode? { nextFormat }

    /// Takes the languages the user speaks as they stand now, for every dictation after this one.
    public func adopt(profile: UserProfile) {
        self.profile = profile
        if !isBusy { inUse = nil }
    }

    /// The tidier this dictation is being run with, which a mid-dictation change does not replace.
    var runningCleaner: any TranscriptCleaning { inUse?.cleaner ?? cleaner }

    /// The overrides this dictation is being run with, for the same reason.
    var runningOverrides: DestinationOverrides { inUse?.overrides ?? destinationOverrides }

    /// The languages this dictation is being listened for and tidied in, for the same reason.
    var runningProfile: UserProfile { inUse?.profile ?? profile }

    /// The dictionary held at the start of this dictation; a word added meanwhile waits for the next.
    var runningCorrector: any WordCorrecting { dictationContext?.corrector ?? corrector }

    /// Which recogniser the next dictation is transcribed by.
    public var speechKind: SpeechEngineKind { speech.kind }

    /// Fixes all three for the dictation about to begin, spending the one-shot format choice when it is a new recording.
    func takeSettings(spendingFormat: Bool = true) {
        let held = spendingFormat ? nextFormat : nil
        if spendingFormat { nextFormat = nil }
        inUse = (cleaner, destinationOverrides.holding(oneShot: held), profile)
    }

    public var currentState: DictationState { state }

    /// Whether the recogniser has loaded and the next dictation will not wait for it.
    public internal(set) var isReady = false
    /// Why the last load ended without a model; cleared by a load that works.
    public internal(set) var lastLoadFailure: SpeechLoadFailureClass?

    /// Whether `prepare` is loading the recogniser right now; a dictation started now gets its words when it ends.
    public var isLoading: Bool { loadsUnderWay > 0 }

    /// Keeps readiness truthful when the speech engine unloads itself.
    public func speechWasReleased() {
        isReady = false
    }

    /// Marks readiness when a lazy reload completes during transcription.
    public func speechWasLoaded() {
        isReady = true
    }

    /// Every state the pipeline passes through, from now on.
    public func states() -> AsyncStream<DictationState> {
        observers.states(startingWith: state)
    }

    // MARK: The sequence

    /// Whether a new dictation can begin, counting one that holds the turn before its state has moved.
    var isBusy: Bool { hasTurn || state.isBusy }

    /// Clears what one attempt learnt about its words, so the next asks afresh.
    func forgetTheLastAttempt() {
        heldWork.cancel()
        dictationWords = nil
        dictationContext = nil
        missedPieces = 0
        inputTooLoud = false
        screenReads = DictationScreenReads()
        sinceRelease = nil
        modelDeadline = nil
        waitedForLoad = false
    }

    /// Abandons the dictation at any stage, inserting nothing; audio already claimed is kept so the speech can be retried.
    public func cancel() async {
        keyDown.pendingCapture?.cancel()
        keyDown.pendingCapture = nil
        keyDown.pendingCaptureElapsed = nil
        nextRoute = .dictation
        cancelledGeneration = generation
        // Read before the key-down work is dropped, since a kept recording is labelled with this screen.
        let seen = keyDown.context ?? dictationContext?.app
        let listenedFor = state == .recording && !hasTurn ? stopwatch?() : nil
        keyDown.cancel()
        heldWork.cancel()
        guard let listenedFor, listenedFor >= Self.restoreThreshold else {
            // A slip or a short take is cancelled silently, as a restart rather than a loss.
            await capture.cancel()
            await settleRecording(wordsLost: true)
            return transition(to: .idle)
        }
        stopwatch = nil
        await capture.cancelKeepingRecording()
        let kept = await offerRestore(seen: seen)
        transition(to: .discarded(DictationDiscard(spokenFor: listenedFor, keptRecording: kept)))
    }

    /// Keeps the cancelled recording for the restore window, or deletes it at once for a secure field.
    private func offerRestore(seen: AppContext?) async -> UUID? {
        guard let kept = await recordings.current() else { return nil }
        guard !destinationIsSecure else {
            await recordings.discard(kept.id)
            return nil
        }
        if let seen {
            let fieldKind = SituationResolver.resolve(from: seen, overrides: runningOverrides).destination
            await recordDestination(seen, fieldKind: fieldKind, for: kept.id)
        }
        restorable?.expiry.cancel()
        let expiry = Task { [clock] in
            do { try await clock.sleep(for: Self.restoreWindow) } catch { return }
            await self.closeRestoreWindow(kept.id)
        }
        restorable = (kept.id, expiry)
        return kept.id
    }

    /// Deletes a cancelled recording nobody restored, and takes its notice down if it is still up.
    private func closeRestoreWindow(_ id: UUID) async {
        guard restorable?.id == id else { return }
        restorable = nil
        await recordings.discard(id)
        if case .discarded(let discard) = state, discard.keptRecording == id { transition(to: .idle) }
    }

    /// Whether the dictation that started at `mine` is abandoned, by itself or by a later cancel.
    func wasCancelled(_ mine: Int) -> Bool {
        guard let cancelledGeneration else { return false }
        return mine <= cancelledGeneration
    }

    /// Returns to rest after the interface has shown the result.
    public func acknowledge() {
        guard !isBusy else { return }
        transition(to: .idle)
    }

    /// The situation and languages a piece is tidied in: the dictation's own, or what this screen implies.
    func tidyingFrame(seeing appContext: AppContext) -> (situation: Situation, profile: UserProfile) {
        (
            dictationContext?.situation
                ?? SituationResolver.resolve(from: appContext, overrides: runningOverrides),
            dictationContext?.profile ?? runningProfile
        )
    }

    /// Everything the pieces and the whole message account for so far, whether or not a page is told.
    func cleaningAccount(including whole: CleaningRecord?) -> CleaningRecord {
        CleaningRecord.merging(cleaningRecords + [whole].compactMap(\.self))
    }

    /// Hands the dictation's account to its page when anything was tidied or skipped; never a secure field.
    func reportCleaning(for delivery: Delivery) async {
        if !cleaningRecords.isEmpty, !destinationIsSecure, delivery != .command {
            var record = CleaningRecord.merging(cleaningRecords)
            record.dictionaryRevision = dictationContext?.corrector.revision
            await cleaningRecorder.record(record)
        }
    }

    /// Keeps a piece's cleaning record for the dictation's account, unless that dictation has ended.
    func keep(_ cleaning: CleaningRecord, for mine: Int) {
        guard isStillRunning(mine) else { return }
        cleaningRecords.append(cleaning)
    }

    /// Whether the dictation that started at `mine` is still the one under way.
    func isStillRunning(_ mine: Int) -> Bool {
        generation == mine && !wasCancelled(mine)
    }

    // MARK: Stages

    /// Where the finished words go.
    enum Delivery {
        case insert
        case copy
        /// Run by the edit commands against the selection; never inserted.
        case command
    }

    /// What the recogniser made of one window.
    enum Heard: Sendable {
        case words(Transcription)
        case nothing
        case missed
    }

    /// Ends the dictation in failure, keeping the audio exactly when the words were lost. See `Docs/recordings.md`.
    func fail(_ failure: DictationFailure) async {
        var failure = failure.markingSecure(destinationIsSecure).markingPrivate(destinationIsPrivate)
            .markingDestination(meantForIdentifier ?? insertedIntoIdentifier)
        let wordsLost = failure.transcript == nil && failure.severity != .informational
        let recording = openRecording
        let kept = await settleRecording(wordsLost: wordsLost)
        if kept, let recording, failure.recovery == nil || failure.recovery == .retry {
            failure = failure.offeringRetry(of: recording)
        }
        transition(to: .failed(failure))
    }

    /// Keeps the open recording when words were lost, or when they landed and a fix may retry it, unless the field is secure.
    @discardableResult
    func settleRecording(wordsLost: Bool, keepingFinished: Bool = false) async -> Bool {
        if screenReads.cost.reads > 0 {
            await metrics.recordScreenReads(screenReads.cost)
            await metrics.recordScreenText(screenReads.lastUnavailable)
        }
        screenReads = DictationScreenReads()
        guard let openRecording else { return false }
        self.openRecording = nil
        // A secure field's audio is not kept for a retry, since its words are a secret.
        guard wordsLost || keepingFinished, !destinationIsSecure else {
            await recordings.discard(openRecording)
            return false
        }
        await keepPrivateWindowFinding(for: openRecording)
        return true
    }

    func transition(to next: DictationState) {
        state = next
        observers.send(next, generation: generation)
    }
}

extension StageTimeout {
    /// Everything optional after key-up together (correction, tidying, the message pass, snippets): the slowest of their limits, so the stages share it rather than add up.
    static let tail = transformation

    /// What each second of audio past one recogniser window adds to the tail: about three times the clean-up measured in `Docs/performance-dictation.md`.
    static let tailPerAudioSecond = Duration.milliseconds(200)

    /// The tail for `audio` of that length, so a long dictation is tidied to its end.
    static func tail(of audio: Duration) -> Duration {
        let past = audio / .seconds(1) - SpeechWindowing.standard.maximumLength
        return tail + tailPerAudioSecond * max(0, past)
    }
}
