import UttrflowCore
import UttrflowSettings

extension SettingsEditor {
    /// Throws a capability's refusal, then writes the switch.
    static func applyToggle(
        _ field: SettingsToggleField,
        isOn: Bool,
        to settings: inout Settings,
        given capabilities: SettingsCapabilities
    ) throws(SettingsRejection) {
        // Turning something off needs no capability; off is a state any Mac can manage.
        if isOn, let reason = unavailability(of: field, given: capabilities, in: settings) {
            throw SettingsRejection(reason: reason)
        }
        switch field {
        case .dictationEnabled: settings.dictationEnabled = isOn
        case .handsFreeEnabled: settings.handsFreeEnabled = isOn
        case .clipboardEnabled: settings.clipboardEnabled = isOn
        case .showsFloatingButton: settings.showsFloatingButton = isOn
        case .shrinksToGripWhenIdle: settings.shrinksToGripWhenIdle = isOn
        case .minimisesWhileDictating: settings.minimisesWhileDictating = isOn
        case .playsSoundWhenRecordingStarts: settings.playsSoundWhenRecordingStarts = isOn
        case .opensAtLogin: settings.opensAtLogin = isOn
        case .checksForUpdatesAutomatically: settings.checksForUpdatesAutomatically = isOn
        case .installsUpdatesAutomatically: settings.installsUpdatesAutomatically = isOn
        case .sharesUsageStatistics: settings.sharesUsageStatistics = isOn
        case .sendsCrashReports: settings.sendsCrashReports = isOn
        case .hidesWindowsFromCapture: settings.hidesWindowsFromCapture = isOn
        case .suggestionsEnabled: settings.suggestions.isEnabled = isOn
        case .quietSuggestions: settings.suggestions.isQuiet = isOn
        case .learnsFromDictation: settings.learnsFromDictation = isOn
        case .keepsNoTranscripts: settings.keepsNoTranscripts = isOn
        case .correctsEnglish: settings.profile.correctsEnglish = isOn
        }
    }

    /// Why a switch cannot be turned on, shared by the row and by ``apply(_:to:given:)``.
    static func unavailability(
        of field: SettingsToggleField,
        given capabilities: SettingsCapabilities,
        in settings: Settings
    ) -> String? {
        switch field {
        case .dictationEnabled, .handsFreeEnabled, .clipboardEnabled, .showsFloatingButton,
            .minimisesWhileDictating, .sharesUsageStatistics:
            nil
        case .shrinksToGripWhenIdle:
            settings.showsFloatingButton
                ? nil : "Turn the floating button on before choosing how it behaves."
        case .playsSoundWhenRecordingStarts:
            capabilities.canPlayRecordingSound
                ? nil
                : "This Mac has no audio output, so there is nothing to play the sound through."
        case .opensAtLogin:
            reasonLoginIsUnavailable(capabilities.launchAtLogin)
        case .installsUpdatesAutomatically:
            capabilities.canCheckForUpdates
                ? nil
                : "This build has no update feed, so there is nothing for it to install."
        case .checksForUpdatesAutomatically:
            capabilities.canCheckForUpdates
                ? nil
                : "This build has no update feed, so there is nothing to check."
        case .suggestionsEnabled, .sendsCrashReports, .hidesWindowsFromCapture, .learnsFromDictation,
            .keepsNoTranscripts:
            nil
        case .quietSuggestions:
            settings.suggestions.isEnabled ? nil : suggestionsAreOff
        case .correctsEnglish:
            SettingsTidyingLevel(preference: settings.engines.transformerPreference) == .light
                && !settings.profile.correctsEnglish
                ? "Choose Standard under Languages to correct your English." : nil
        }
    }

    /// Why macOS will not open Uttrflow at login, or `nil` when it will.
    static func reasonLoginIsUnavailable(_ status: LaunchAtLoginStatus) -> String? {
        switch status {
        case .enabled, .disabled:
            nil
        case .requiresApproval:
            "macOS is waiting for you to allow Uttrflow under Login Items in System Settings."
        case .unavailable:
            "This copy of Uttrflow is not installed as an app, so macOS has no login item for it."
        }
    }

    /// Refuses a shortcut another one already holds, naming it so the user knows what to change.
    static func clash(
        for action: ShortcutAction, binding: HotkeyBinding, in settings: Settings
    ) -> SettingsRejection? {
        guard let other = settings.shortcuts.action(holding: binding, besides: action) else {
            return nil
        }
        return SettingsRejection(
            reason: "That is already the \(ShortcutRegistry.label(for: other).lowercased()) shortcut.")
    }
}
