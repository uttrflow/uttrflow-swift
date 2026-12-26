import Foundation
import UttrflowSettings
import Testing

@testable import UttrflowUX

@Suite("The notice about privacy choices that are gone", .bug(id: 8881))
struct EarlierChoicesNoticeTests {
    private func notice(_ json: String) throws -> EarlierChoicesNotice? {
        EarlierChoicesNotice(for: try JSONDecoder().decode(Settings.self, from: Data(json.utf8)))
    }

    @Test("is never shown to a person who made none")
    func notShown() throws {
        #expect(EarlierChoicesNotice(for: .default) == nil)
        #expect(try notice("{}") == nil)
    }

    @Test("names one choice in the singular")
    func oneChoice() throws {
        let notice = try #require(try notice(#"{"transcriptRetentionDays": 3}"#))
        #expect(notice.choices == ["Keep dictations for: 3 days"])
        #expect(notice.message.hasSuffix("This choice of yours no longer exists:"))
        #expect(notice.keepTitle == "Keep dictations" && notice.deleteTitle == "Delete after 7 days")
    }

    @Test("names every choice in the words its setting used")
    func everyChoice() throws {
        let notice = try #require(
            try notice(
                """
                {"keepsNoTranscripts": true, "historyExcludedApplications": ["com.example.records"],
                 "learningExcludedApplications": ["com.example.journal"], "contextLevel": "identity",
                 "contextLevelOverrides": {"overrides": [
                   {"bundleIdentifier": "com.example.vault", "applicationName": "Vault", "level": "identity"}]},
                 "learnsFromDictation": false}
                """))
        #expect(notice.message.hasSuffix("These choices of yours no longer exist:"))
        #expect(notice.choices.count == 6)
        #expect(notice.choices.first == "Keep no dictation text")
        #expect(notice.choices[1].hasPrefix("Left out of History: "))
        #expect(notice.choices[2].hasPrefix("Never learn from: "))
        #expect(
            notice.choices[3...] == ["App name only", "App name only: Vault", "Learn from my dictation: off"])
        #expect(notice.closing.contains("words it learned stay"))
    }
}
