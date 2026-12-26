import AppKit
import SwiftUI
import Testing
import UttrflowSettings
import UttrflowUX

@testable import Uttrflow

@MainActor
@Suite("The notice about privacy choices, as drawn", .bug(id: 8881))
struct EarlierChoicesSheetTests {
    private func height(_ json: String) throws -> CGFloat {
        let settings = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        let notice = try #require(EarlierChoicesNotice(for: settings))
        let host = NSHostingView(rootView: EarlierChoicesSheet(notice: notice, onIntent: { _ in }).card)
        #expect(host.fittingSize.width == 480)
        return host.fittingSize.height
    }

    @Test("grows by a line for each choice it names, so none is cut off")
    func growsWithItsChoices() throws {
        let one = try height(#"{"transcriptRetentionDays": 3}"#)
        let three = try height(
            #"{"transcriptRetentionDays": 3, "learnsFromDictation": false, "contextLevel": "identity"}"#)
        #expect(one > 0)
        #expect(three >= one + 2 * 12)
    }
}
