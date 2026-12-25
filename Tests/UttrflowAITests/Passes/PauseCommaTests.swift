import Testing
import UttrflowCore

@testable import UttrflowAI

/// A transcription whose words are timed, with the given silence after each position in `pauses`.
private func timed(_ text: String, pauses: [Int: Duration]) -> Transcription {
    var clock = Duration.zero
    let words = text.split(separator: " ").enumerated().map { index, word in
        let start = clock
        clock += .milliseconds(300)
        let end = clock
        clock += pauses[index] ?? .milliseconds(100)
        return TranscribedWord(text: String(word), confidence: 1, start: start, end: end)
    }
    return Transcription(
        text: text, segments: [TranscriptionSegment(text: text, start: .zero, end: clock, words: words)])
}

private func ms(_ value: Int) -> Duration { .milliseconds(value) }

private func punctuated(_ text: String, pauses: [Int: Duration]) -> String {
    PauseCommaPass().apply(Draft(transcription: timed(text, pauses: pauses))).text
}

@Suite("PauseCommaPass commas")
struct PauseCommaTests {
    @Test(
        "puts a comma after sorry, thanks or done where the speaker paused",
        arguments: [
            (
                "rollback done error rate is back to normal", [1: ms(450)],
                "rollback done, error rate is back to normal"
            ),
            ("sorry was busy will call in a bit", [0: ms(400)], "sorry, was busy will call in a bit"),
            ("thanks marcy i'll pick up the keys", [0: ms(350)], "thanks, marcy i'll pick up the keys"),
        ])
    func commaAtPause(text: String, pauses: [Int: Duration], expected: String) {
        #expect(punctuated(text, pauses: pauses) == expected)
    }

    @Test(
        "a thinking pause of one to three seconds places no full stop",
        arguments: [
            (
                "sorry was busy will call in a bit", [0: ms(400), 2: ms(1_000)],
                "sorry, was busy will call in a bit"
            ),
            ("the kettle boiled the tea is ready", [2: ms(1_000)], "the kettle boiled the tea is ready"),
            (
                "turn the lights on we are leaving now", [3: ms(2_000)],
                "turn the lights on we are leaving now"
            ),
            (
                "we changed the retry limit in the worker", [1: ms(3_000), 4: ms(3_000)],
                "we changed the retry limit in the worker"
            ),
        ])
    func thinkingPause(text: String, pauses: [Int: Duration], expected: String) {
        #expect(punctuated(text, pauses: pauses) == expected)
        let whole = CleaningPipeline.standard.run(Draft(transcription: timed(text, pauses: pauses))).text
        #expect(whole.filter { $0 == "." }.count == 1, "only the message's own closing stop: \(whole)")
    }

    @Test(
        "reads a full stop's name set apart by pauses on both sides as the mark, and the same words run on as words"
    )
    func pausedFullStop() {
        let text = "the server is back online full stop we will monitor it overnight"
        let pass = SpokenPunctuationPass()
        #expect(
            pass.apply(Draft(transcription: timed(text, pauses: [4: ms(1_000), 6: ms(1_000)]))).text
                == "the server is back online. we will monitor it overnight")
        #expect(pass.apply(Draft(transcription: timed(text, pauses: [:]))).text == text)
    }

    @Test("leaves untimed words alone")
    func untimed() {
        #expect(
            PauseCommaPass().apply(Draft(text: "sorry was busy will call in a bit")).text
                == "sorry was busy will call in a bit")
    }

    @Test(
        "leaves the words alone without a pause long enough",
        arguments: [
            ("rollback done error rate is back to normal", [Int: Duration]()),
            ("rollback done error rate is back to normal", [1: Duration.milliseconds(150)]),
            ("sorry was busy will call in a bit", [Int: Duration]()),
        ])
    func noPauseNoComma(text: String, pauses: [Int: Duration]) {
        #expect(punctuated(text, pauses: pauses) == text)
    }

    @Test("a pause after any other word places no comma")
    func otherWordsKeepTheirPause() {
        let text = "yesterday i finished the login screen refactor"
        #expect(punctuated(text, pauses: [0: .milliseconds(450), 3: .milliseconds(450)]) == text)
    }

    @Test("a head that carries on into its phrase takes no comma")
    func headCarriesOn() {
        #expect(
            punctuated("thanks for the lift", pauses: [0: .milliseconds(450)]) == "thanks for the lift")
        #expect(
            punctuated("i am done with the report", pauses: [2: .milliseconds(450)])
                == "i am done with the report")
    }

    @Test("a head already carrying a mark, or ending the text, is left alone")
    func markedOrLast() {
        #expect(
            punctuated("sorry, was busy", pauses: [0: .milliseconds(450)]) == "sorry, was busy")
        #expect(punctuated("all done", pauses: [1: .milliseconds(450)]) == "all done")
    }

    @Test("a head in code takes no comma")
    func notInCode() {
        let draft = Draft(
            transcription: timed("sorry was busy", pauses: [0: .milliseconds(450)]))
        #expect(PauseCommaPass(destination: .codeEditor).apply(draft).text == "sorry was busy")
    }
}
