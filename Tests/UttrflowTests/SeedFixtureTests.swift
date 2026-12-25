import Foundation
import Testing
import UttrflowAI
import UttrflowClipboard
import UttrflowHistory

@testable import Uttrflow

struct SeedFixtureTests {
    private let fixture = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Fixtures/seed-demo.json").path(percentEncoded: false)

    private func container() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "seed-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func fixtureVariableIsIgnoredWithoutTheContainerVariable() {
        #expect(SeedFixture.path(in: ["UTTRFLOW_SEED_FIXTURE": fixture]) == nil)
        let both = ["UTTRFLOW_TEST_CONTAINER": "/x", "UTTRFLOW_SEED_FIXTURE": fixture]
        #expect(SeedFixture.path(in: both) == fixture)
    }

    @Test func seedingWithoutTheContainerLeavesTheStoresEmpty() async throws {
        let home = try container()
        defer { try? FileManager.default.removeItem(at: home) }
        SeedFixture.seed(
            container: home, environment: ["UTTRFLOW_SEED_FIXTURE": fixture], encryptedStore: nil)
        let history = DictationHistoryStore(file: DictationHistoryStore.defaultFile(in: home))
        #expect(await history.records(keeping: .init(days: 3_650, now: Date())).isEmpty)
    }

    @Test func seedingFillsHistoryClipboardAndSnippets() async throws {
        let home = try container()
        defer { try? FileManager.default.removeItem(at: home) }
        SeedFixture.seed(
            container: home,
            environment: ["UTTRFLOW_TEST_CONTAINER": home.path, "UTTRFLOW_SEED_FIXTURE": fixture],
            encryptedStore: nil)
        let now = Date()
        let history = DictationHistoryStore(file: DictationHistoryStore.defaultFile(in: home))
        let records = await history.records(keeping: .init(days: 3_650, now: now))
        #expect(records.count == 3)
        #expect(records.first?.text.hasPrefix("Let's move the design review") == true)
        let clipboard = ClipboardStore(file: ClipboardStore.defaultFile(in: home))
        let clips = await clipboard.clips(keeping: ClipRetention(days: 3_650, now: now))
        #expect(clips.count == 3)
        #expect(clips.contains { $0.isPinned })
        let snippets = SnippetStore(file: SnippetStore.defaultFile(in: home))
        #expect(await snippets.snippets().count == 2)
    }

    @Test func aMissingOrBrokenFileSeedsNothing() throws {
        #expect(SeedFixture.read(at: "/nonexistent/seed.json") == nil)
        let bad = try container().appending(path: "bad.json")
        try Data("not json".utf8).write(to: bad)
        #expect(SeedFixture.read(at: bad.path) == nil)
    }
}
