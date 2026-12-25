// Invented dictations, clips and snippets for a test-container launch.

import Foundation
import UttrflowAI
import UttrflowClipboard
import UttrflowCore
import UttrflowHistory

/// A JSON file of invented content, written through the stores' own APIs before the app opens them.
struct SeedFixture: Decodable, Equatable {
    struct Dictation: Decodable, Equatable {
        let text: String
        let minutesAgo: Int
        let application: String?
        let bundleIdentifier: String?
    }

    struct Copy: Decodable, Equatable {
        let text: String
        let kind: ClipKind
        let minutesAgo: Int
        let source: String?
        let isPinned: Bool?
    }

    struct Shortcut: Decodable, Equatable {
        let trigger: String
        let expansion: String
    }

    var dictations: [Dictation] = []
    var clips: [Copy] = []
    var snippets: [Shortcut] = []

    private enum CodingKeys: String, CodingKey { case dictations, clips, snippets }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        dictations = try values.decodeIfPresent([Dictation].self, forKey: .dictations) ?? []
        clips = try values.decodeIfPresent([Copy].self, forKey: .clips) ?? []
        snippets = try values.decodeIfPresent([Shortcut].self, forKey: .snippets) ?? []
    }

    /// The fixture path, only when a test container is also set; the variable alone is ignored.
    static func path(in environment: [String: String]) -> String? {
        guard environment["UTTRFLOW_TEST_CONTAINER"] != nil else { return nil }
        return environment["UTTRFLOW_SEED_FIXTURE"]
    }

    /// Reads the file, or nil when it is missing or not a fixture.
    static func read(at path: String) -> SeedFixture? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        return try? JSONDecoder().decode(SeedFixture.self, from: data)
    }

    /// Writes every entry, oldest first so the newest ends on top; one that a store refuses is skipped.
    func write(
        to history: DictationHistoryStore, clipboard: ClipboardStore, snippets store: SnippetStore,
        now: Date = Date()
    ) async {
        let days = 3_650
        for entry in dictations.sorted(by: { $0.minutesAgo > $1.minutesAgo }) {
            let record = DictationRecord(
                text: entry.text, when: now.addingTimeInterval(-Double(entry.minutesAgo) * 60),
                applicationName: entry.application, applicationIdentifier: entry.bundleIdentifier)
            _ = try? await history.append(record, keeping: Retention(days: days, now: now))
        }
        let retention = ClipRetention(days: days, now: now)
        for entry in clips.sorted(by: { $0.minutesAgo > $1.minutesAgo }) {
            let clip = Clip(
                text: entry.text, kind: entry.kind,
                copiedAt: now.addingTimeInterval(-Double(entry.minutesAgo) * 60),
                source: entry.source, isPinned: entry.isPinned ?? false)
            _ = try? await clipboard.record(clip, keeping: retention)
        }
        for entry in snippets {
            let snippet = Snippet(trigger: entry.trigger, expansion: entry.expansion, created: now)
            _ = try? await store.save(snippet)
        }
    }

    /// Loads the file named by the environment into the stores in `container`, blocking until done.
    static func seed(
        container: URL, environment: [String: String], encryptedStore: EncryptedStore?
    ) {
        guard let path = path(in: environment), let fixture = read(at: path) else { return }
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            await fixture.write(
                to: DictationHistoryStore(
                    file: DictationHistoryStore.defaultFile(in: container), encryptedStore: encryptedStore),
                clipboard: ClipboardStore(
                    file: ClipboardStore.defaultFile(in: container), encryptedStore: encryptedStore),
                snippets: SnippetStore(
                    file: SnippetStore.defaultFile(in: container), encryptedStore: encryptedStore))
            done.signal()
        }
        done.wait()
    }
}
