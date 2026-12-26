import UttrflowCore
import UttrflowSettings

extension SettingsPresenter {
    // MARK: - Languages

    /// The row saying which languages Uttrflow listens for, as chips with the rest to add.
    static func listenForRow(_ settings: Settings) -> SettingsRow {
        let spoken = settings.profile.preferredLanguages
        let offered = SettingsLanguage.offered
        return SettingsRow(
            id: "spokenLanguages",
            label: "Listen for",
            explanation: "Uttrflow needs at least one",
            control: .languages(
                chips: offered.filter { spoken.contains($0.code) }.map { language in
                    SettingsChip(
                        id: language.id, title: language.name,
                        // The last language cannot come off, so its chip offers no ×.
                        removal: spoken.count > 1 ? .spokenLanguage(language.code, isSpoken: false) : nil)
                },
                add: offered.filter { !spoken.contains($0.code) }.map { language in
                    SettingsOption(
                        id: language.id, title: language.name,
                        change: .spokenLanguage(language.code, isSpoken: true))
                }),
            icon: .symbol("globe", .info))
    }

    /// The Apple Intelligence cause and its recovery, shown beside the tidying level when it is unavailable.
    static func foundationModelAvailabilityRow(_ capabilities: SettingsCapabilities) -> SettingsRow? {
        guard case .unavailable(let reason) = capabilities.foundationModelAvailability else { return nil }
        let label: String
        let explanation: String
        let control: SettingsControl
        switch reason {
        case .appleIntelligenceDisabled:
            label = "Apple Intelligence is switched off"
            explanation = "Turn it on in System Settings to use full clean-up."
            control = .action(
                title: "Open System Settings", change: .openSystemSettings(.appleIntelligence))
        case .modelNotReady:
            label = "Apple Intelligence model is downloading"
            explanation = "Full clean-up will be available when the download finishes."
            control = .status("Downloading")
        case .deviceNotEligible:
            label = "This Mac cannot run Apple Intelligence"
            explanation = "Uttrflow will continue cleaning up with its built-in rules."
            control = .status("Unavailable")
        case .other(let detail):
            label = "Apple Intelligence is unavailable"
            explanation = detail
            control = .status("Unavailable")
        }
        return SettingsRow(
            id: "foundationModelAvailability", label: label, explanation: explanation,
            control: control, icon: .symbol("sparkles", .suggestion))
    }

    /// Languages: which languages Uttrflow listens for.
    static func languages(_ settings: Settings) -> SettingsPane {
        SettingsPane(
            tab: .languages,
            title: title(of: .languages),
            banner: nil,
            groups: [
                SettingsGroup(id: "spoken", title: "Languages you speak", rows: [listenForRow(settings)])
            ],
            callout: SettingsCallout(
                symbolName: "info.circle",
                message:
                    "Mixing English and Hindi in one sentence is expected and handled. Hindi is "
                    + "written in Latin letters the way people type it, never Devanagari, never "
                    + "translated."))
    }

}
