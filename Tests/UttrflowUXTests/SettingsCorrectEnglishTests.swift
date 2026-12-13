import Foundation
import Testing
import UttrflowCore
import UttrflowSettings

@testable import UttrflowUX

@Suite("The Correct my English switch", .bug(id: 8461))
struct SettingsCorrectEnglishTests {
    @Test("is on before anything is chosen")
    func onByDefault() {
        #expect(Settings.default.profile.correctsEnglish)
    }

    @Test("sits under speech recognition on the Dictation tab")
    func onDictationTab() {
        let pane = SettingsPresenter.dictation(.default, .everything, .nothing)
        let recognition = pane.groups.first { $0.id == "correction" }
        #expect(recognition?.rows.contains { $0.id == SettingsToggleField.correctsEnglish.rawValue } == true)
    }

    @Test("is saved off")
    func savedOff() throws {
        let updated = try SettingsEditor.apply(.toggle(.correctsEnglish, isOn: false), to: .default)
        #expect(!updated.profile.correctsEnglish)
        let reloaded = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(updated))
        #expect(!reloaded.profile.correctsEnglish)
    }

    @Test("cannot be switched on at the light level")
    func needsStandard() throws {
        var light = try SettingsEditor.apply(.tidying(.light), to: .default)
        light.profile.correctsEnglish = false
        #expect(throws: SettingsRejection.self) {
            try SettingsEditor.apply(.toggle(.correctsEnglish, isOn: true), to: light)
        }
    }
}
