// The privacy choices earlier builds offered, kept in force until the person has been told they are gone. See `Docs/settings-decoding.md`.

public import struct Foundation.Date
public import UttrflowCore

extension Settings {
    /// One privacy choice stored by an earlier build that Settings has no control for.
    public enum EarlierChoice: Sendable, Equatable {
        case keepsNoTranscripts
        case leftOutOfHistory([String])
        case neverLearnsFrom([String])
        case nameOnly
        case nameOnlyIn([ContextLevelOverride])
        case learnsNothing
        case retention(days: Int)
    }

    /// The choices still waiting for an answer, in the order the notice lists them; empty once answered.
    public var earlierChoices: [EarlierChoice] {
        guard !privacyChoicesAnswered else { return [] }
        let nameOnlyApps = contextLevelOverrides.overrides.filter { $0.level == .identity }
        var choices: [EarlierChoice] = []
        if keepsNoTranscripts { choices.append(.keepsNoTranscripts) }
        if !historyExcludedApplications.isEmpty {
            choices.append(.leftOutOfHistory(historyExcludedApplications))
        }
        if !learningExcludedApplications.isEmpty {
            choices.append(.neverLearnsFrom(learningExcludedApplications))
        }
        if contextLevel == .identity { choices.append(.nameOnly) }
        if !nameOnlyApps.isEmpty { choices.append(.nameOnlyIn(nameOnlyApps)) }
        if !learnsFromDictation { choices.append(.learnsNothing) }
        if transcriptRetentionDays < Settings.keepAlwaysDays {
            choices.append(.retention(days: transcriptRetentionDays))
        }
        return choices
    }

    /// Whether dictations are deleted by age, which is seven days except under an earlier choice.
    public var deletesOldDictations: Bool { transcriptRetentionDays < Settings.keepAlwaysDays }

    /// How long learned rows live: for good, or as long as History under an earlier choice still waiting for its answer.
    public var learnedRetentionDays: Int {
        privacyChoicesAnswered ? Settings.keepAlwaysDays : transcriptRetentionDays
    }

    /// Keeps dictations until they are deleted by hand, or deletes them after seven days.
    public mutating func setDeletesOldDictations(_ isOn: Bool) {
        transcriptRetentionDays = isOn ? Settings.defaultRetentionDays : Settings.keepAlwaysDays
    }

    /// Ends every earlier choice; what was dictated while learning was refused still teaches nothing.
    public mutating func answerEarlierChoices(deletingOldDictations: Bool, at moment: Date) {
        if !learnsFromDictation || !learningExcludedApplications.isEmpty { learnsSince = moment }
        privacyChoicesAnswered = true
        settleRetiredChoices()
        setDeletesOldDictations(deletingOldDictations)
    }

    /// Puts back to automatic whatever this build has no control for, once nothing is waiting for an answer.
    mutating func settleRetiredChoices() {
        engines.transformerPreference = EngineConfiguration.default.transformerPreference
        profile.pauses = .usual
        guard earlierChoices.isEmpty else { return }
        privacyChoicesAnswered = true
        let shipped = Settings.default
        learnsFromDictation = shipped.learnsFromDictation
        keepsNoTranscripts = shipped.keepsNoTranscripts
        historyExcludedApplications = shipped.historyExcludedApplications
        learningExcludedApplications = shipped.learningExcludedApplications
        contextLevel = shipped.contextLevel
        contextLevelOverrides = shipped.contextLevelOverrides
        // A period other than seven days can only be a hand-edited file here.
        setDeletesOldDictations(deletesOldDictations)
    }
}
