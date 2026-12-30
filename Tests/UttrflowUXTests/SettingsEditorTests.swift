import Foundation
import UttrflowCore
import UttrflowSettings
import Testing

@testable import UttrflowUX

// MARK: - Fixtures

/// A Mac that can do nothing but the floor.
private let barestMac = SettingsCapabilities(
    launchAtLogin: .unavailable,
    canPlayRecordingSound: false,
    readyTransformers: [SettingsEngines.floor])

/// Applies a change and throws on a refusal, for changes that are setting-up rather than subject.
private func applied(
    _ change: SettingsChange,
    to settings: Settings = .default,
    given capabilities: SettingsCapabilities = .everything
) throws -> Settings {
    try SettingsEditor.apply(change, to: settings, given: capabilities)
}

/// The sentence a refused change carries, or `nil` when the change is accepted.
private func refusal(
    _ change: SettingsChange,
    to settings: Settings = .default,
    given capabilities: SettingsCapabilities = .everything
) -> String? {
    do {
        _ = try SettingsEditor.apply(change, to: settings, given: capabilities)
        return nil
    } catch {
        return error.reason
    }
}

// MARK: - Shortcut

@Suite("The shortcut cannot be saved undeliverable")
struct SettingsShortcutValidationTests {
    @Test("warns for every Globe-key action except Do Nothing when hold-Fn is selected")
    func holdFnWarnsForEveryAssignedGlobeAction() {
        for (rawValue, title) in [
            (1, "Change Input Source"), (2, "Show Emoji & Symbols"), (3, "Start Dictation"),
        ] {
            var capabilities = SettingsCapabilities.everything
            capabilities.globeKeyAction = GlobeKeyAction(rawValue: rawValue)

            #expect(capabilities.globeKeyWarning(for: .functionHold)?.contains(title) == true)
            #expect(capabilities.globeKeyWarning(for: .controlOptionHold) == nil)
        }
        var noAction = SettingsCapabilities.everything
        noAction.globeKeyAction = GlobeKeyAction(rawValue: 0)
        #expect(noAction.globeKeyWarning(for: .functionHold) == nil)
    }

    @Test("saves a shortcut macOS would deliver")
    func acceptsDeliverable() throws {
        let binding = HotkeyBinding(keyCode: 40, modifiers: [.command, .shift])
        #expect(try applied(.shortcut(.dictate, binding)).hotkey == binding)
    }

    @Test("refuses Option plus Space and printable keys because they can type into the focused app")
    func refusesOptionCharacterShortcuts() {
        for binding in [.optionSpace, HotkeyBinding(keyCode: 0, modifiers: [.option])] {
            let reason = refusal(.shortcut(.dictate, binding))
            #expect(reason?.contains("Option") == true, "\(binding)")
            #expect(reason?.contains("type into the app") == true, "\(binding)")
        }
    }

    @Test("accepts Option with Control or Command plus a letter, which types nothing")
    func acceptsOptionShortcutsThatTypeNothing() {
        let bindings = [
            HotkeyBinding(keyCode: 8, modifiers: [.control, .option]),
            HotkeyBinding(keyCode: 0, modifiers: [.command, .option]),
            HotkeyBinding(keyCode: 0, modifiers: [.command, .option, .shift]),
        ]
        for binding in bindings {
            #expect(refusal(.shortcut(.dictate, binding)) == nil, "\(binding)")
        }
        #expect(
            refusal(.shortcut(.dictate, HotkeyBinding(keyCode: 0, modifiers: [.option, .shift])))?
                .contains("type into the app") == true)
    }

    @Test("refuses macOS shortcuts that open system UI or change the input source")
    func refusesReservedDictateShortcuts() {
        let spotlightReason = refusal(.shortcut(.dictate, HotkeyBinding(keyCode: 49, modifiers: [.command])))
        #expect(spotlightReason?.contains("⌘Space opens Spotlight") == true)

        let shortcuts = [
            HotkeyBinding(keyCode: 49, modifiers: [.control]),
            HotkeyBinding(keyCode: 48, modifiers: [.command]),
        ]
        for binding in shortcuts {
            #expect(
                refusal(.shortcut(.dictate, binding))?.contains("Choose another Dictate shortcut") == true)
        }
    }

    @Test("keeps held modifier and Fn Dictate bindings available")
    func acceptsListenOnlyBindings() {
        #expect(refusal(.shortcut(.dictate, .controlOptionHold)) == nil)
        #expect(refusal(.shortcut(.dictate, .functionHold)) == nil)
    }

    @Test("refuses a shortcut with no modifier, and says to add one")
    func refusesBareKey() {
        let reason = refusal(.shortcut(.dictate, HotkeyBinding(keyCode: 40, modifiers: [])))
        #expect(reason?.contains("⌘") == true)
    }

    @Test("accepts F13 alone as the Dictate shortcut, which a foot switch sends")
    func acceptsTextlessKeyAlone() {
        #expect(refusal(.shortcut(.dictate, HotkeyBinding(keyCode: 105, modifiers: []))) == nil)
    }

    @Test("still refuses a letter or F5 alone with the typing reason", arguments: [UInt16(0), 96])
    func refusesTypingKeyAlone(keyCode: UInt16) {
        let reason = refusal(.shortcut(.dictate, HotkeyBinding(keyCode: keyCode, modifiers: [])))
        #expect(reason == "Hold ⌘, ⌥, ⌃ or ⇧ as well, or the shortcut would fire while you type.")
    }

    @Test("refuses F13 alone for every claimed action, and says why")
    func refusesTextlessKeyForClaimedAction() {
        let bare = HotkeyBinding(keyCode: 105, modifiers: [])
        for action: ShortcutAction in [.clipboard, .pasteLastTranscript, .copyLastTranscript] {
            #expect(refusal(.shortcut(action, bare)) == SettingsEditor.bareKeyNotClaimable, "\(action)")
        }
    }

    @Test("refuses a key code no keyboard sends")
    func refusesUndeliverableKeys() {
        // 0x80 is past the 7-bit virtual key range, so nothing can press it.
        let reason = refusal(.shortcut(.dictate, HotkeyBinding(keyCode: 0x80, modifiers: [.control])))
        #expect(reason != nil)
        #expect(reason?.contains("did not come from the keyboard") == true)
    }

    /// The sentence covers only what it can mean: a key code no keyboard sends.
    @Test("accepts a modifier combination held on its own for the observed action")
    func acceptsHeldModifierCombination() {
        // 58 is Option's own key code — what arrives when ⌃⌥ is pressed in the field.
        #expect(
            refusal(.shortcut(.dictate, HotkeyBinding(keyCode: 58, modifiers: [.control, .option]))) == nil)
    }

    /// Issue 1207: Carbon rejects a held-modifier-only combination outright, so a claimed action can never arm it.
    @Test("refuses a held modifier combination for every claimed action, and says why")
    func refusesHeldModifierCombinationForClaimedAction() {
        let heldChord = HotkeyBinding(keyCode: 58, modifiers: [.control, .option])
        for action: ShortcutAction in [.clipboard, .pasteLastTranscript, .copyLastTranscript] {
            #expect(
                refusal(.shortcut(action, heldChord)) == SettingsEditor.heldChordNotClaimable, "\(action)")
        }
    }

    @Test("refuses another action's shortcut by name without changing settings")
    func refusesDuplicateShortcut() throws {
        let settings = Settings.default
        let before = settings
        let clipboardBinding = try #require(settings.clipboardHotkey)

        #expect(throws: SettingsRejection(reason: "That is already the clipboard shortcut.")) {
            try SettingsEditor.apply(.shortcut(.dictate, clipboardBinding), to: settings)
        }

        #expect(settings == before)
    }

    @Test("refuses an incoherent binding with the registration reason")
    func refusesIncoherentBinding() {
        let binding = HotkeyBinding(keyCode: 58, modifiers: [.control])
        #expect(!binding.isCoherent)
        #expect(
            refusal(.shortcut(.dictate, binding))
                == "That combination did not register cleanly. Press and hold it again.")
    }

    /// Issue 342: ⌘C, ⌥→ and ⌥A all fired a bare-modifier binding, so the sentence has to say why and what to do.
    @Test("refuses ⌘, ⌥, ⌃ or ⇧ held on its own and caveats its Fn suggestion")
    func refusesABareModifier() {
        for binding in [
            HotkeyBinding(keyCode: 55, modifiers: [.command]),
            HotkeyBinding(keyCode: 61, modifiers: []),
            HotkeyBinding(keyCode: 59, modifiers: [.control]),
            HotkeyBinding(keyCode: 60, modifiers: [.shift]),
        ] {
            #expect(refusal(.shortcut(.dictate, binding)) == SettingsEditor.bareModifier, "\(binding)")
        }
        #expect(SettingsEditor.bareModifier.contains("Do Nothing"))
    }

    @Test("choosing a shortcut again clears the note that it was returned to its default")
    func choosingClearsTheReturnedNote() throws {
        var settings = Settings.default
        settings.shortcutsReturnedToDefault = [.dictate, .clipboard]

        let updated = try SettingsEditor.apply(.shortcut(.dictate, .functionHold), to: settings)

        #expect(updated.shortcutsReturnedToDefault == [.clipboard])
    }

    @Test("clearing a shortcut leaves that action with no keys and every other one alone")
    func clearingLeavesNone() throws {
        for action in ShortcutAction.allCases {
            let updated = try applied(.clearShortcut(action))

            #expect(!updated.shortcuts.isBound(action), "\(action)")
            for other in ShortcutAction.allCases where other != action {
                let shipped = ShortcutSet.default.bindings(for: other)
                #expect(updated.shortcuts.bindings(for: other) == shipped)
            }
        }
    }

    @Test("clearing a shortcut forgets that it was returned to its default")
    func clearingForgetsTheReturnedNote() throws {
        var settings = Settings.default
        settings.shortcutsReturnedToDefault = [.clipboard, .dictate]

        let updated = try applied(.clearShortcut(.clipboard), to: settings)

        #expect(updated.shortcutsReturnedToDefault == [.dictate])
    }

    @Test("restoring defaults changes only the shortcuts")
    func restoreTouchesOnlyShortcuts() throws {
        var settings = Settings.default
        settings.shortcuts.removeAll(from: .dictate)
        settings.shortcuts.replace(at: 0, with: .optionSpace, for: .clipboard)
        settings.shortcutsReturnedToDefault = [.copyLastTranscript]
        settings.clipboardRetentionDays = 3
        settings.appearance = .dark

        let restored = try applied(.restoreDefaultShortcuts, to: settings)

        #expect(restored.shortcuts == ShortcutSet.default)
        #expect(restored.shortcutsReturnedToDefault.isEmpty)
        var expected = settings
        expected.shortcuts = .default
        expected.shortcutsReturnedToDefault = []
        #expect(restored == expected)
    }

    @Test("leaves the previous shortcut in force when the new one is refused")
    func previousShortcutSurvives() {
        var settings = Settings.default
        settings.hotkey = HotkeyBinding(keyCode: 40, modifiers: [.command])
        let refused = try? SettingsEditor.apply(
            .shortcut(.dictate, HotkeyBinding(keyCode: 40, modifiers: [])), to: settings)
        #expect(refused == nil)
        #expect(settings.hotkey == HotkeyBinding(keyCode: 40, modifiers: [.command]))
    }
}

// MARK: - Retention

@Suite("Retention offers only periods the store keeps")
struct SettingsRetentionTests {
    @Test("a clipboard period changes the clipboard setting alone and refuses an unoffered one")
    func clipboardPeriodIsIndependent() throws {
        let settings = Settings.default
        let updated = try SettingsEditor.apply(.clipboardRetention(days: 30), to: settings)
        #expect(updated.clipboardRetentionDays == 30)
        #expect(updated.transcriptRetentionDays == settings.transcriptRetentionDays)
        #expect(throws: SettingsRejection.self) {
            try SettingsEditor.apply(.clipboardRetention(days: 5), to: settings)
        }
    }

    @Test("every finite period offered fits within the stored retention ceiling")
    func offeredDaysFitWithinTheCeiling() {
        #expect(SettingsRetention.finiteOfferedDays.allSatisfy { $0 <= Settings.maximumFiniteRetentionDays })
    }

    @Test("the shipped default is one of the periods on offer")
    func defaultIsOffered() {
        #expect(SettingsRetention.offeredDays.contains(Settings.defaultTranscriptRetentionDays))
    }

    @Test("offers Always first, and reads it as a word rather than a number of days")
    func alwaysComesFirst() {
        #expect(SettingsRetention.offeredDays.first == Settings.keepAlwaysDays)
        #expect(SettingsRetention.title(days: Settings.keepAlwaysDays) == "Always")
        #expect(SettingsRetention.isAlways(days: Settings.keepAlwaysDays))
        #expect(!SettingsRetention.isAlways(days: 90))
    }

    @Test("says one day in the singular")
    func titlesReadNaturally() {
        #expect(SettingsRetention.title(days: 1) == "1 day")
        #expect(SettingsRetention.title(days: 7) == "7 days")
    }
}

// MARK: - Capabilities

@Suite("A control whose capability is missing says so instead of doing nothing")
struct SettingsCapabilityTests {
    @Test("refuses the sound cue on a Mac with nothing to play it through")
    func refusesSoundWithoutOutput() {
        let reason = refusal(
            .toggle(.playsSoundWhenRecordingStarts, isOn: true), given: barestMac)
        #expect(reason?.contains("no audio output") == true)
    }

    @Test("lets the cue be turned off even when it could not be turned on")
    func offNeedsNoCapability() throws {
        var settings = Settings.default
        settings.playsSoundWhenRecordingStarts = true
        let updated = try applied(
            .toggle(.playsSoundWhenRecordingStarts, isOn: false), to: settings, given: barestMac)
        #expect(!updated.playsSoundWhenRecordingStarts)
    }

    @Test("explains each way macOS can refuse to open the app at login")
    func explainsLoginStatuses() {
        let refusals: [LaunchAtLoginStatus: Bool] = [
            .enabled: false, .disabled: false, .requiresApproval: true, .unavailable: true,
        ]
        for (status, isRefused) in refusals {
            var capabilities = SettingsCapabilities.everything
            capabilities.launchAtLogin = status
            let reason = refusal(.toggle(.opensAtLogin, isOn: true), given: capabilities)
            #expect((reason != nil) == isRefused, "\(status) was handled the wrong way round")
        }
    }

    @Test("counts only engines above the floor as tidying beyond it")
    func floorAloneIsNotTidyingBeyondIt() {
        #expect(!barestMac.canTidyBeyondTheFloor)
        #expect(SettingsCapabilities.everything.canTidyBeyondTheFloor)
    }

    @Test("will not let the grip be configured while there is no button to grip")
    func gripDependsOnTheButton() {
        var settings = Settings.default
        settings.showsFloatingButton = false
        #expect(refusal(.toggle(.shrinksToGripWhenIdle, isOn: true), to: settings) != nil)
        #expect(refusal(.toggle(.showsFloatingButton, isOn: true), to: settings) == nil)
    }
}

// MARK: - Everything else a change can be

@Suite("Applying a change")
struct SettingsChangeTests {
    @Test("writes every switch to its own field and nothing else")
    func everyToggleHasABacking() throws {
        for field in SettingsToggleField.allCases {
            var settings = Settings.default
            // Cleared first, since both switches have a dependency that is not the subject here.
            settings.showsFloatingButton = true
            settings.suggestions.isEnabled = true
            let off = try applied(.toggle(field, isOn: false), to: settings)
            #expect(!SettingsPresenter.value(of: field, in: off), "\(field) did not go off")

            let on = try applied(.toggle(field, isOn: true), to: off)
            #expect(SettingsPresenter.value(of: field, in: on), "\(field) did not come back on")
        }
    }

    @Test("writes the activation and the anchor")
    func writesTheSimpleFields() throws {
        #expect(try applied(.activation(.pressToToggle)).hotkeyActivation == .pressToToggle)
        #expect(try applied(.anchor(.rightEdge)).floatingButtonAnchor == .rightEdge)
    }

    @Test("adds a language, and ignores adding one already there")
    func addsALanguage() throws {
        let added = try applied(.spokenLanguage(.hindi, isSpoken: true))
        #expect(added.profile.preferredLanguages == [.english, .hindi])
        #expect(try applied(.spokenLanguage(.hindi, isSpoken: true), to: added) == added)
    }

    @Test("removes a language, but never the last one")
    func keepsAtLeastOneLanguage() throws {
        let both = try applied(.spokenLanguage(.hindi, isSpoken: true))
        let one = try applied(.spokenLanguage(.english, isSpoken: false), to: both)
        #expect(one.profile.preferredLanguages == [.hindi])

        let reason = refusal(.spokenLanguage(.hindi, isSpoken: false), to: one)
        #expect(reason?.contains("at least one language") == true)
    }

    @Test("switches a spoken command, and refuses every step that always runs")
    func switchesOnlySpokenCommands() throws {
        #expect(try applied(.cleaningStep(.spokenEmoji, isOn: true)).cleaning.runs(.spokenEmoji))
        #expect(try !applied(.cleaningStep(.layoutWords, isOn: false)).cleaning.runs(.layoutWords))
        for step in CleaningSteps.offered where !CleaningSteps.spokenCommands.contains(step) {
            #expect(refusal(.cleaningStep(step.id, isOn: false)) != nil, "\(step.name)")
        }
    }

    @Test("carries the sentence the user is shown")
    func rejectionCarriesItsReason() {
        #expect(SettingsRejection(reason: "no").reason == "no")
    }
}
