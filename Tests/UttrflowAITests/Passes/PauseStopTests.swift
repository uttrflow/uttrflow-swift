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
    PauseStopPass().apply(Draft(transcription: timed(text, pauses: pauses))).text
}

@Suite("PauseStopPass")
struct PauseStopTests {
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
        "ends the sentence at a long pause where the words on both sides are clauses of their own",
        arguments: [
            ("the kettle boiled the tea is ready", 2, "the kettle boiled. the tea is ready"),
            (
                "the room is booked do you need anything else", 3,
                "the room is booked. do you need anything else"
            ),
            (
                "the meeting moved to noon please update your calendar", 4,
                "the meeting moved to noon. please update your calendar"
            ),
            (
                "the shop gave us a discount someone will need to buy a hose", 5,
                "the shop gave us a discount. someone will need to buy a hose"
            ),
            (
                "we planned a budget each family could pay a little at the start", 3,
                "we planned a budget. each family could pay a little at the start"
            ),
            (
                "they want a simple plan we drew the beds in rows", 4,
                "they want a simple plan. we drew the beds in rows"
            ),
        ])
    func twoClauses(text: String, after: Int, expected: String) {
        #expect(punctuated(text, pauses: [after: ms(1_000)]) == expected)
        #expect(punctuated(text, pauses: [after: ms(500)]) == text)
        #expect(punctuated(text, pauses: [:]) == text)
    }

    @Test("a thinking pause early in the next clause does not hide the sentence end before it")
    func pauseInsideTheNextClause() {
        #expect(
            punctuated("the kettle boiled the tea is ready", pauses: [2: ms(1_000), 4: ms(1_000)])
                == "the kettle boiled. the tea is ready")
        #expect(
            punctuated("we changed the retry limit in the worker", pauses: [4: ms(1_000), 5: ms(1_000)])
                == "we changed the retry limit in the worker")
    }

    @Test(
        "writes no stop where a clause belongs to the words before the pause",
        arguments: [
            ("i think we should move the launch", 1), ("she said the build is green", 1),
            ("we found the app is slow", 1), ("i told him the server is down", 2),
            ("the problem is the cache is cold", 2), ("when the build is green we ship the app", 4),
            ("we read the report the team wrote last week", 3),
            ("we read the report the team wrote this week", 3),
            ("this is the app the team builds every day", 3),
            ("send me the file you mentioned yesterday", 3),
            ("the thing we built is a small tool", 3), ("make sure the tests are green", 1),
            ("we need the room the class is booked for", 3),
            ("we ship when the tests pass the app is ready", 5),
            ("we need the tool the team wants to buy", 3), ("this is the lot the council gave us", 3),
            ("the whole thing we created the app is slow", 4), ("i like the screen we made for the demo", 3),
        ])
    func oneSentence(text: String, after: Int) {
        for pause in [1_000, 2_000, 3_000] {
            #expect(punctuated(text, pauses: [after: ms(pause)]) == text)
        }
    }

    /// Invented speech with no marks: a full stop ends each sentence, and a bar is a pause inside one.
    private static let unmarked = """
        we cleaned the hall | after the party. the chairs go back on the truck. there is still paint \
        on the floor. close the side door | before you leave. she keeps the spare key | under the mat. \
        the shop sells lamps | that are made by hand. our guests arrive at noon. please bring the big table
        """

    /// The unmarked words, with a second and a half of silence at every full stop and bar.
    private static func unmarkedSpeech() -> (words: String, pauses: [Int: Duration]) {
        var words: [String] = []
        var pauses: [Int: Duration] = [:]
        for token in unmarked.split(separator: " ") {
            if token == "|" || token.hasSuffix(".") {
                pauses[token == "|" ? words.count - 1 : words.count] = ms(1_500)
            }
            if token != "|" { words.append(token.filter { $0 != "." }) }
        }
        return (words.joined(separator: " "), pauses)
    }

    @Test("long speech written with no marks takes its stops at sentence ends and none at a thinking pause")
    func unmarkedSpeechTakesStops() {
        let speech = Self.unmarkedSpeech()
        #expect(punctuated(speech.words, pauses: speech.pauses) == Self.unmarked.replacing(" |", with: ""))
    }

    @Test("a sentence the recogniser ended takes no stop from the looser reading, however long the text")
    func markedSpeechKeepsItsStops() {
        let marked = Array(repeating: "We cleaned the hall | the chairs go back on the truck.", count: 6)
        let words = marked.joined(separator: " ").replacing(" |", with: "")
        let pauses = Dictionary(uniqueKeysWithValues: (0..<6).map { ($0 * 11 + 3, ms(1_500)) })
        #expect(punctuated(words, pauses: pauses) == words)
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
            PauseStopPass().apply(Draft(text: "sorry was busy will call in a bit")).text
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
        #expect(PauseStopPass(destination: .codeEditor).apply(draft).text == "sorry was busy")
    }
}
