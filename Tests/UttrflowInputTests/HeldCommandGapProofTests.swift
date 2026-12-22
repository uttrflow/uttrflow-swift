import CoreGraphics
import Dispatch
import Testing
import UttrflowPredict

@testable import UttrflowInput

@Suite("Held command keys during the disarmed accept gap")
struct HeldCommandGapProofTests {
    @Test("replay ordinary typing but defer Escape until there is a matching offer")
    func escapeWaitsForAnOffer() throws {
        let queue = DispatchQueue(label: "test.held-command-gap")
        let source = DispatchSource.makeUserDataAddSource(queue: queue)
        source.resume()
        let state = TapState(signal: source)

        func key(_ code: CGKeyCode) throws -> CGEvent {
            try #require(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true))
        }

        #expect(state.arm(.tab))
        #expect(state.takes(try key(48)))
        #expect(state.arm([]))
        #expect(state.takes(try key(0)))
        #expect(state.takes(try key(53)))

        var posted: [Int64] = []
        _ = state.releaseHeldKeys { event in
            posted.append(event.getIntegerValueField(.keyboardEventKeycode))
        }
        #expect(posted == [0])
    }
}
