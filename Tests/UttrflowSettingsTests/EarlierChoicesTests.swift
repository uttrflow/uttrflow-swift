import Foundation
import UttrflowCore
import Testing

@testable import UttrflowSettings

@Suite("Privacy choices earlier builds offered", .bug(id: 8881))
struct EarlierChoicesTests {
    private func decode(_ json: String) throws -> Settings {
        try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
    }

    /// A file from an earlier build with every retired privacy choice made.
    private static let everyChoice = """
        {"keepsNoTranscripts": true, "historyExcludedApplications": ["com.example.records"],
         "learningExcludedApplications": ["com.example.journal"], "contextLevel": "identity",
         "contextLevelOverrides": {"overrides": [
           {"bundleIdentifier": "com.example.vault", "applicationName": "Vault", "level": "identity"},
           {"bundleIdentifier": "com.example.notes", "applicationName": "Notes", "level": "nearCaret"}]},
         "learnsFromDictation": false, "transcriptRetentionDays": 3}
        """

    @Test("stay in force, and are listed, until they are answered")
    func stayInForce() throws {
        let settings = try decode(Self.everyChoice)
        #expect(!settings.privacyChoicesAnswered)
        #expect(settings.keepsNoTranscripts && !settings.learnsFromDictation)
        #expect(settings.contextLevel == .identity)
        #expect(settings.learnedRetentionDays == 3)
        #expect(
            settings.earlierChoices == [
                .keepsNoTranscripts, .leftOutOfHistory(["com.example.records"]),
                .neverLearnsFrom(["com.example.journal"]), .nameOnly,
                .nameOnlyIn([
                    ContextLevelOverride(
                        bundleIdentifier: "com.example.vault", applicationName: "Vault", level: .identity)
                ]),
                .learnsNothing, .retention(days: 3),
            ])
        let reloaded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings))
        #expect(reloaded == settings)
    }

    @Test(
        "end with the answer, and what was said under a refusal still teaches nothing",
        arguments: [true, false])
    func endWithTheAnswer(deleting: Bool) throws {
        let moment = Date(timeIntervalSinceReferenceDate: 811_800_000)
        var settings = try decode(Self.everyChoice)
        settings.answerEarlierChoices(deletingOldDictations: deleting, at: moment)
        #expect(settings.transcriptRetentionDays == (deleting ? 7 : Settings.keepAlwaysDays))
        #expect(settings.learnedRetentionDays == Settings.keepAlwaysDays)
        #expect(settings.learnsSince == moment)
        #expect(settings.earlierChoices.isEmpty)
        var expected = Settings(
            shortcuts: .earlierDefault, privacyChoicesAnswered: true, learnsSince: moment)
        expected.setDeletesOldDictations(deleting)
        #expect(settings == expected)
        #expect(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)) == settings)
    }

    @Test("ask nothing of a person who made none")
    func nothingToAnswer() throws {
        #expect(try decode("{}").privacyChoicesAnswered)
        #expect(Settings.default.earlierChoices.isEmpty)
        var kept = try decode(#"{"transcriptRetentionDays": 7}"#)
        #expect(kept.earlierChoices == [.retention(days: 7)])
        kept.answerEarlierChoices(deletingOldDictations: false, at: Date())
        #expect(kept.learnsSince == nil)
    }

    @Test("are ignored in a file that says they were answered")
    func answeredFileIgnoresThem() throws {
        let settings = try decode(
            #"{"privacyChoicesAnswered": true, "keepsNoTranscripts": true, "transcriptRetentionDays": 30}"#)
        #expect(!settings.keepsNoTranscripts)
        #expect(settings.transcriptRetentionDays == 7)
    }

    @Test("a file that switched clean-up steps, pauses or the level off runs them all again")
    func qualityIsAutomatic() throws {
        let settings = try decode(
            """
            {"cleaning": {"switchedOff": ["fillers", "layoutWords"], "switchedOn": ["spokenEmoji"]},
             "profile": {"preferredLanguages": ["hi"], "pauses": "veryLong", "correctsEnglish": false},
             "engines": {"transformerPreference": ["rules"]}}
            """)
        #expect(settings.cleaning.runs(.fillers))
        #expect(!settings.cleaning.runs(.layoutWords) && settings.cleaning.runs(.spokenEmoji))
        #expect(settings.profile == UserProfile(preferredLanguages: [.hindi]))
        #expect(settings.engines == .default)
    }
}
