// Tests for PauseLength.

import Foundation
import Testing

@testable import UttrflowCore

@Suite("PauseLength")
struct PauseLengthTests {
    @Test("a longer choice asks for a longer silence before a sentence ends")
    func longerChoicesWaitLonger() {
        let waits = PauseLength.allCases.map(\.sentencePause)
        #expect(waits == waits.sorted())
        #expect(Set(waits).count == waits.count)
        #expect(waits.allSatisfy { $0.isFinite })
    }

    @Test("reads a profile saved before the setting existed as usual pauses")
    func oldProfileReadsAsUsual() throws {
        let saved = Data(#"{"preferredLanguages":["en"]}"#.utf8)
        #expect(try JSONDecoder().decode(UserProfile.self, from: saved).pauses == .usual)
        let long = UserProfile(pauses: .long)
        #expect(try JSONDecoder().decode(UserProfile.self, from: JSONEncoder().encode(long)) == long)
    }
}
