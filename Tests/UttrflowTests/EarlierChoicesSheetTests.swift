import AppKit
import ApplicationServices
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

    private func elements(under root: AnyObject) -> [AnyObject] {
        let children = (root.accessibilityChildren?() ?? []).map { $0 as AnyObject }
        return [root] + children.flatMap { elements(under: $0) }
    }

    /// Suspends, which lets the run loop turn, until `found` yields a value; the test's time limit ends a wait that never does.
    private func awaiting<Value>(_ found: () -> Value?) async throws -> Value {
        while true {
            if let value = found() { return value }
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test(
        "each button gives its own answer, and only one of them deletes dictations",
        .enabled(if: AXIsProcessTrusted(), "SwiftUI exposes controls only to a trusted accessibility client"),
        .timeLimit(.minutes(1)))
    func buttonsAnswer() async throws {
        let settings = try JSONDecoder().decode(
            Settings.self, from: Data(#"{"transcriptRetentionDays": 3}"#.utf8))
        let notice = try #require(EarlierChoicesNotice(for: settings))
        var answers: [MainIntent] = []
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.finishLaunching()
        let window = NSWindow(
            contentRect: NSRect(x: -4_000, y: -4_000, width: 800, height: 600),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: EarlierChoicesSheet(notice: notice) { answers.append($0) })
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        await askAsAnAssistiveApp()

        for (title, deletes) in [(notice.keepTitle, false), (notice.deleteTitle, true)] {
            answers = []
            let button = try await awaiting {
                elements(under: host).first {
                    $0.accessibilityRole?() == .button && $0.accessibilityLabel?() as? String == title
                }
            }
            #expect(button.accessibilityPerformPress?() == true)
            // A press reports success before its action has run.
            _ = try await awaiting { answers.first }
            #expect(answers == [.answerEarlierChoices(deletingOldDictations: deletes)])
        }
    }
}
