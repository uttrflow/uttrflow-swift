/// A switch the user can throw, named so a row and a change cannot disagree about the field.
public enum SettingsToggleField: String, Sendable, Equatable, CaseIterable {
    case dictationEnabled
    case handsFreeEnabled
    case clipboardEnabled
    case showsFloatingButton
    case shrinksToGripWhenIdle
    case minimisesWhileDictating
    case playsSoundWhenRecordingStarts
    case opensAtLogin
    case checksForUpdatesAutomatically
    case installsUpdatesAutomatically
    case sharesUsageStatistics
    case sendsCrashReports
    case hidesWindowsFromCapture
    case suggestionsEnabled
    case quietSuggestions
    case learnsFromDictation
    case keepsNoTranscripts
    case correctsEnglish
}
