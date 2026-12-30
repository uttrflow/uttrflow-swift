// Forgetting: the levels the Settings screen offers, what each removes, and who removes it.
public import UttrflowCore
import struct Foundation.Date
public import UttrflowDictionary
public import UttrflowHistory
public import UttrflowClipboard
public import UttrflowSettings

// MARK: - What can be undone

/// The levels of forgetting Settings offers: everything of a kind, or everything of a place.
public enum SettingsReset: Sendable, Equatable, Hashable {
    /// Everything Uttrflow worked out for itself. Hand-added words survive.
    case learnedWords
    /// Everything, back to a fresh install.
    case everything
    /// The clipboard history alone; pinned, named and filed clips and everything else stay.
    case clipboardHistory
    /// Every completion learned in one application, offered beside that application in the list.
    case suggestions(inApplication: String)
    /// Everything the evidence ledger records about this user; declarations such as the dictionary stay.
    case persona
    /// One fact from the persona list, leaving every other fact.
    case personaFact(PersonaFact)
}

/// One thing a reset removes, so what a level means is decided here and not in the app layer.
public enum SettingsResetTarget: Sendable, Equatable {
    /// The words Uttrflow inferred, leaving the ones the user typed in.
    case learnedWords
    /// How this person writes, counted from their dictations.
    case learnedStyle
    /// The dictionary in full, hand-added words included.
    case everyWord
    /// Every saved transcript.
    case history
    /// Every preference on this screen, back to its default.
    case preferences
    /// Everything the clipboard kept, which is a separate file holding a copy of every dictation.
    case clipboard
    /// The clipboard history, sparing every pinned, named and filed clip.
    case clipboardHistory
    /// Every completion one application taught, leaving every other application's.
    case suggestions(inApplication: String)
    /// Every completion there is, which a fresh install has none of.
    case everySuggestion
    /// Every recording kept for a retry, each one the user's voice.
    case recordings
    /// Every snippet the user wrote.
    case snippets
    /// Every answer about which applications completions may learn from.
    case suggestionConsent
    /// The downloaded suggestion model and its cache files.
    case suggestionModel
    /// Every observation the app recorded about how this user speaks, which a fresh install has none of.
    case evidence
    /// The rows behind one persona fact.
    case evidenceFact(PersonaFact)
}

extension SettingsReset {
    /// Everything this level removes, in order, and never two opinions about the dictionary.
    public var targets: [SettingsResetTarget] {
        switch self {
        case .learnedWords: [.learnedWords, .learnedStyle]
        case .everything:
            [
                .everyWord, .history, .clipboard, .everySuggestion, .recordings, .snippets,
                .suggestionConsent, .suggestionModel, .evidence, .preferences,
            ]
        case .clipboardHistory: [.clipboardHistory]
        case .suggestions(let application): [.suggestions(inApplication: application)]
        case .persona: [.evidence]
        case .personaFact(let fact): [.evidenceFact(fact)]
        }
    }

    /// Whether the last dictation's words go too, which every reset that clears the transcripts does.
    public var forgetsTheLastDictation: Bool { targets.contains(.history) }

    /// Whether a dictation under way writes to what this removes, so running both leaves its words behind.
    public var meetsADictation: Bool {
        targets.contains { target in
            switch target {
            case .learnedWords, .learnedStyle, .everyWord, .history, .clipboard, .clipboardHistory,
                .recordings,
                .evidence, .evidenceFact:
                true
            case .preferences, .suggestions, .everySuggestion, .snippets, .suggestionConsent,
                .suggestionModel:
                false
            }
        }
    }

    /// Whether the user is asked first, which only what nothing brings back requires.
    public var isConfirmed: Bool {
        switch self {
        case .learnedWords, .personaFact: false
        case .everything, .clipboardHistory, .suggestions, .persona: true
        }
    }
}

// MARK: - What there is to remove

/// How much of this user is in the app, counted, so a destructive button can say what it takes.
public struct SettingsPersonalisation: Sendable, Equatable {
    /// Words Uttrflow inferred, whether from a correction or merely from watching.
    public let learnedWords: Int

    /// Words the user typed in themselves.
    public let addedWords: Int

    /// Transcripts still inside the retention window, which is all there are to see.
    public let transcripts: Int

    /// Every app kept history went into, newest first and one per app; the frontmost one, while Settings is open, is Uttrflow.
    public let recentDictationApps: [SettingsApp]

    /// Apps no table row names, most dictated first, read from the history so it is cleared with it.
    public let plainTextApps: [PlainTextApp]

    /// How many completions each application has taught, keyed by bundle identifier.
    public let suggestions: [String: Int]
    /// Applications the completion loop has met but that have taught it nothing yet.
    public let met: Set<String>

    /// Requests this Mac made in the last 30 days, by purpose; a purpose with none is absent.
    public let network: [NetworkPurpose: NetworkTally]

    /// What the evidence ledger records about this user, one removable item per fact.
    public let persona: [PersonaItem]

    /// What each store occupies on this Mac, from the size of its files.
    public let storage: [LocalStoreUsage]

    /// Takes the counts as given, lower-casing bundle identifiers so a lookup cannot miss.
    public init(
        learnedWords: Int, addedWords: Int, transcripts: Int,
        recentDictationApps: [SettingsApp] = [], plainTextApps: [PlainTextApp] = [],
        suggestions: [String: Int] = [:],
        met: Set<String> = [], network: [NetworkPurpose: NetworkTally] = [:],
        persona: [PersonaItem] = [], storage: [LocalStoreUsage] = []
    ) {
        self.plainTextApps = plainTextApps
        self.storage = storage
        self.persona = persona
        self.network = network
        self.learnedWords = learnedWords
        self.addedWords = addedWords
        self.transcripts = transcripts
        self.recentDictationApps = recentDictationApps
        self.suggestions = suggestions.reduce(into: [:]) { $0[ApplicationKey.of($1.key)] = $1.value }
        self.met = Set(met.map { $0.lowercased() })
    }

    /// How much one application has taught, which is what the button beside it will take.
    public func suggestions(from bundleIdentifier: String) -> Int {
        suggestions[ApplicationKey.of(bundleIdentifier)] ?? 0
    }

    /// Every application the Suggestions list should name: one that has taught something, or that the loop has met.
    public var applicationsWithSuggestions: Set<String> {
        Set(suggestions.filter { $0.value > 0 }.keys).union(met)
    }

    /// Counts a dictionary as it stands; a shipped word is neither learned nor the user's, so it is neither here.
    public init(
        entries: [DictionaryEntry], transcripts: Int, recentDictationApps: [SettingsApp] = [],
        plainTextApps: [PlainTextApp] = [],
        suggestions: [String: Int] = [:], met: Set<String> = [],
        network: [NetworkPurpose: NetworkTally] = [:], persona: [PersonaItem] = [],
        storage: [LocalStoreUsage] = []
    ) {
        self.init(
            learnedWords: entries.count(where: { $0.origin == .learned || $0.origin == .observed }),
            addedWords: entries.count(where: { $0.origin == .added }),
            transcripts: transcripts,
            recentDictationApps: recentDictationApps, plainTextApps: plainTextApps,
            suggestions: suggestions, met: met, network: network, persona: persona, storage: storage)
    }

    /// A fresh install, and what a window shows before it has asked.
    public static let nothing = SettingsPersonalisation(
        learnedWords: 0, addedWords: 0, transcripts: 0)

    /// Every word, however it got there.
    public var words: Int { learnedWords + addedWords }

    /// Whether there is anything of the user's to remove at all.
    public var isEmpty: Bool {
        words == 0 && transcripts == 0 && applicationsWithSuggestions.isEmpty && persona.isEmpty
    }
}

// MARK: - Who does the removing

/// A reset could not be finished; ``SettingsEditor`` holds the sentence that says so.
public struct SettingsResetFailure: Error, Sendable, Equatable {
    /// The failure carries nothing, so there is nothing to give it.
    public init() {}
}

/// Where learned completions live, so a reset reaches them without this module holding any SQL.
public protocol SuggestionCorpus: Sendable {
    /// How many completions each application has taught, keyed by bundle identifier.
    func learnedSuggestions() async -> [String: Int]

    /// Forgets everything learned in one application.
    func forgetSuggestions(from bundleIdentifier: String) async throws

    /// Forgets every completion there is, which a fresh install has none of.
    func forgetEverySuggestion() async throws
}

/// Where this user's personalisation lives, as a boundary a test can drive without any files.
public protocol SettingsPersonalisationStore: Sendable {
    /// What there is to remove now, counted under the retention promise in force.
    func personalisation(keeping retention: Retention) async -> SettingsPersonalisation

    /// Removes everything a level names, throwing ``SettingsResetFailure`` when the disk refuses.
    func carryOut(_ reset: SettingsReset) async throws(SettingsResetFailure)
}

/// Files other modules own that a fresh install has none of, each forgotten by the closure its owner hands in.
public struct KeptElsewhere: Sendable {
    let recordings: @Sendable () async throws -> Void
    let snippets: @Sendable () async throws -> Void
    let suggestionConsent: @Sendable () async throws -> Void
    let suggestionModel: @Sendable () async throws -> Void
    let revokeEncryptionKey: @Sendable () async throws -> Void

    /// Each closure defaults to doing nothing, for a build or a test that keeps none of these.
    public init(
        recordings: @escaping @Sendable () async throws -> Void = {},
        snippets: @escaping @Sendable () async throws -> Void = {},
        suggestionConsent: @escaping @Sendable () async throws -> Void = {},
        suggestionModel: @escaping @Sendable () async throws -> Void = {},
        revokeEncryptionKey: @escaping @Sendable () async throws -> Void = {}
    ) {
        self.recordings = recordings
        self.snippets = snippets
        self.suggestionConsent = suggestionConsent
        self.suggestionModel = suggestionModel
        self.revokeEncryptionKey = revokeEncryptionKey
    }
}

/// The real store: this Mac's files, holding no opinion the stores themselves do not.
public struct FilePersonalisationStore: SettingsPersonalisationStore {
    private let dictionary: PersonalDictionaryStore
    private let history: DictationHistoryStore
    private let clipboard: ClipboardStore
    private let suggestions: (any SuggestionCorpus)?
    /// Applications the completion loop has met, asked for as a closure so this module needs no capture store.
    private let met: @Sendable () -> Set<String>
    private let elsewhere: KeptElsewhere
    private let ledger: NetworkActivityLedger
    /// Absent when the app has no encryption, since the ledger is never written in plain text.
    private let evidence: EvidenceLedgerStore?
    /// How many days learned rows live, which outlasts the dictations they came from.
    private let learnedRetentionDays: @Sendable () -> Int
    /// Reads what each store occupies on disk through a closure, so a test needs no Application Support folder.
    private let storage: @Sendable () -> [LocalStoreUsage]

    /// The corpus is optional: a build with tab-to-complete unwired has none to reach.
    public init(
        dictionary: PersonalDictionaryStore,
        history: DictationHistoryStore,
        clipboard: ClipboardStore,
        suggestions: (any SuggestionCorpus)? = nil,
        met: @escaping @Sendable () -> Set<String> = { [] },
        elsewhere: KeptElsewhere = KeptElsewhere(),
        ledger: NetworkActivityLedger,
        evidence: EvidenceLedgerStore? = nil,
        learnedRetentionDays: @escaping @Sendable () -> Int = { Settings.keepAlwaysDays },
        storage: @escaping @Sendable () -> [LocalStoreUsage] = { [] }
    ) {
        self.storage = storage
        self.ledger = ledger
        self.evidence = evidence
        self.learnedRetentionDays = learnedRetentionDays
        self.dictionary = dictionary
        self.history = history
        self.clipboard = clipboard
        self.suggestions = suggestions
        self.met = met
        self.elsewhere = elsewhere
    }

    /// Counts the dictionary, the transcripts still inside the promise, and the completions.
    public func personalisation(keeping retention: Retention) async -> SettingsPersonalisation {
        // `records(keeping:)` applies the promise to the disk too, so the count is what is there.
        let kept = await history.records(keeping: retention)
        // Learned rows keep their own promise, so counting never deletes what was learned with the text.
        let rows =
            await evidence?.rows(keeping: RetentionWindow(days: learnedRetentionDays(), now: retention.now))
            ?? []
        let entries = await dictionary.allEntries()
        return await SettingsPersonalisation(
            entries: entries,
            transcripts: kept.count,
            recentDictationApps: Self.recentApps(in: kept),
            plainTextApps: Self.plainTextApps(in: kept),
            suggestions: suggestions?.learnedSuggestions() ?? [:],
            met: met(), network: ledger.activity().tallies(at: Date()),
            persona: PersonaProfile.items(from: rows, entries: entries), storage: storage())
    }

    /// Each app a kept dictation named, newest use first, under the name its newest named record gave it.
    static func recentApps(in records: [DictationRecord]) -> [SettingsApp] {
        var apps: [SettingsApp] = []
        var index: [String: Int] = [:]
        for record in records.sorted(by: { $0.when > $1.when }) {
            guard let bundle = record.applicationIdentifier, !bundle.isEmpty else { continue }
            let name = record.applicationName.flatMap { $0.isEmpty ? nil : $0 }
            if let at = index[ApplicationKey.of(bundle)] {
                if apps[at].name == nil, let name {
                    apps[at] = SettingsApp(bundleIdentifier: apps[at].bundleIdentifier, name: name)
                }
                continue
            }
            index[ApplicationKey.of(bundle)] = apps.count
            apps.append(SettingsApp(bundleIdentifier: bundle, name: name))
        }
        return apps
    }

    /// Each named app no table row covers, counted by dictation and called by its latest name, most dictated first.
    static func plainTextApps(in records: [DictationRecord]) -> [PlainTextApp] {
        var latest: [String: DictationRecord] = [:]
        var counts: [String: Int] = [:]
        for record in records {
            guard let bundle = record.applicationIdentifier, !bundle.isEmpty else { continue }
            let key = ApplicationKey.of(bundle)
            counts[key, default: 0] += 1
            if latest[key].map({ $0.when <= record.when }) ?? true { latest[key] = record }
        }
        return latest.values.compactMap { record -> PlainTextApp? in
            guard let bundle = record.applicationIdentifier else { return nil }
            let app = AppContext(applicationName: record.applicationName, bundleIdentifier: bundle)
            guard DestinationClassifier.rule(for: app) == nil else { return nil }
            return PlainTextApp(
                app: SettingsApp(bundleIdentifier: bundle, name: record.applicationName),
                dictations: counts[ApplicationKey.of(bundle)] ?? 0)
        }
        .sorted { ($1.dictations, $0.app.title.lowercased()) < ($0.dictations, $1.app.title.lowercased()) }
    }

    /// Hands each of the level's targets to the store that owns it.
    public func carryOut(_ reset: SettingsReset) async throws(SettingsResetFailure) {
        // Every target is tried even after one refuses, so one stuck store cannot keep the others' data.
        var refused = false
        for target in reset.targets {
            do { try await remove(target) } catch { refused = true }
        }
        // Keep the only decryption key until every reset target has reported success.
        if !refused, reset == .everything {
            do { try await elsewhere.revokeEncryptionKey() } catch { refused = true }
        }
        if refused { throw SettingsResetFailure() }
    }

    /// One target, handed to whichever store owns it; ``SettingsSession`` owns the preferences.
    private func remove(_ target: SettingsResetTarget) async throws {
        switch target {
        case .learnedWords: try await dictionary.removeLearned()
        case .learnedStyle: try await evidence?.forget(kinds: PersonaFact.styleKinds)
        case .everyWord: try await dictionary.removeEverything()
        case .history: try await history.deleteEverything()
        // `forgetEverything` takes pinned clips too, which is what a fresh install means.
        case .clipboard: try await clipboard.forgetEverything()
        // The window is the longest there is, so only the history goes and the age of a clip decides nothing.
        case .clipboardHistory:
            _ = try await clipboard.deleteEverything(
                keeping: ClipRetention(days: Settings.keepAlwaysDays, now: Date()))
        case .suggestions(let application):
            try await suggestions?.forgetSuggestions(from: application)
        case .everySuggestion: try await suggestions?.forgetEverySuggestion()
        case .recordings: try await elsewhere.recordings()
        case .snippets: try await elsewhere.snippets()
        case .suggestionConsent: try await elsewhere.suggestionConsent()
        case .suggestionModel: try await elsewhere.suggestionModel()
        case .evidence: try await evidence?.reset()
        case .evidenceFact(let fact):
            if let subject = fact.subject {
                try await evidence?.forget(subject: subject, kinds: fact.kinds)
            } else {
                try await evidence?.forget(kinds: fact.kinds)
            }
        case .preferences: break
        }
    }
}
