import Testing

@testable import UttrflowAI
@testable import UttrflowCore
@testable import UttrflowPipeline
@testable import UttrflowTestSupport

/// Words timed 300 ms each and 100 ms apart, with a pause of the given milliseconds after each position.
private func timed(_ text: String, pauses: [Int: Int]) -> Transcription {
    var clock = 0
    let words = WordTokens.words(text, .display).enumerated().map { index, word in
        let start = clock
        clock += 300
        let end = clock
        clock += pauses[index] ?? 100
        return TranscribedWord(
            text: word, confidence: 1, start: .milliseconds(start), end: .milliseconds(end))
    }
    return Transcription(
        text: text,
        segments: [TranscriptionSegment(text: text, start: .zero, end: .milliseconds(clock), words: words)],
        audioDuration: .milliseconds(clock))
}

@Suite("A dictation is tidied as one text, so a pause alone never writes a full stop")
struct WholeTextTidyingTests {
    private static let document = AppContext.fixture(
        applicationName: "TextEdit", bundleIdentifier: "com.apple.TextEdit", documentName: "Notes")

    private func written(_ heard: [Transcription], seeing context: AppContext = document) async -> String? {
        await DictationPipeline(
            capture: FakeAudioCaptureEngine(), speech: FakeSpeechEngine(), cleaner: ScenarioCleaners.rules,
            context: FakeContextEngine(), inserter: FakeTextInserter()
        ).clean(heard, seeing: context).text
    }

    /// Sentences a speaker stops to think inside, with the words the pauses fall after.
    private static let thinking: [(text: String, after: [Int])] = [
        ("the whole thing we created utter flow thinking that it is not good enough", [4, 6]),
        ("we should move the retry logic into the worker before the next release", [3, 8]),
        ("the cache is keyed by the user id and the region of the request", [2, 7]),
        ("i want the settings page to load the profile first", [4]),
        ("the build failed on the arm runner after the toolchain update", [2, 6]),
    ]

    @Test("three pieces of one sentence come back as one sentence")
    func piecesOfOneSentence() async {
        let pieces = [
            "the whole thing we created", "utter flow", "thinking that it is not good enough",
        ]
        #expect(
            await written(pieces.map { Transcription(text: $0) }, seeing: AppContext())
                == "The whole thing we created utter flow thinking that it is not good enough.")
    }

    @Test(
        "a thinking pause of one to three seconds inside a sentence writes no stop",
        arguments: thinking.indices, [1_000, 2_000, 3_000])
    func thinkingPauses(index: Int, pause: Int) async throws {
        let (text, after) = Self.thinking[index]
        let words = WordTokens.words(text, .display)
        let inOneWindow = timed(
            text, pauses: Dictionary(uniqueKeysWithValues: after.map { ($0, pause) }))
        let bounds = [0] + after.map { $0 + 1 } + [words.count]
        let cut = zip(bounds, bounds.dropFirst()).map { start, end in
            Transcription(
                text: words[start..<end].joined(separator: " "), trailingSilence: .milliseconds(pause))
        }
        for heard in [[inOneWindow], cut] {
            let result = try #require(await written(heard))
            #expect(result.filter { $0 == "." }.count == 1, "\(result)")
            #expect(result.hasSuffix(".") && !result.contains("\n"), "\(result)")
        }
    }

    @Test(
        "a stop the recogniser heard at a cut stays unless the sentence runs on",
        arguments: [
            (
                ["We shipped the build.", "The tests are green."],
                "We shipped the build. The tests are green."
            ),
            (
                ["We moved the review.", "um", "To the Thursday slot."],
                "We moved the review to the Thursday slot."
            ),
            (["Use the \"Save", "As\" option."], "Use the \"Save As\" option."),
        ])
    func heardStops(pieces: [String], expected: String) async {
        #expect(await written(pieces.map { Transcription(text: $0) }) == expected)
    }

    @Test("a stop inside a sentence is taken back before the pause behind it could part a paragraph")
    func pauseAfterAFalseStop() async {
        let heard = timed(
            "You can swap seats. By the back row. The lamp is on.", pauses: [3: 2_600, 7: 300])
        #expect(await written([heard]) == "You can swap seats by the back row. The lamp is on.")
    }

    @Test("a condition that closes one window keeps its stop, as the sentence before it may be its own")
    func conditionAfterASentence() async {
        let pieces = ["Bring the red coat. If you plan to stay.", "We painted the shed."]
        #expect(
            await written(pieces.map { Transcription(text: $0) })
                == "Bring the red coat if you plan to stay. We painted the shed.")
    }

    @Test("a window that opens on a condition keeps the stop its own main clause earned")
    func conditionThenMainClause() async {
        let pieces = ["If the oven is hot put the tray in.", "The timer is on the shelf."]
        #expect(
            await written(pieces.map { Transcription(text: $0) })
                == "If the oven is hot put the tray in. The timer is on the shelf.")
    }

    @Test(
        "a mark said alone after a pause is written onto the words before it",
        arguments: [
            ("We shipped it", "full stop", "We shipped it."),
            ("Did we ship it", "question mark", "Did we ship it?"),
        ])
    func markSaidAlone(said: String, mark: String, expected: String) async {
        #expect(await written([Transcription(text: said), Transcription(text: mark)]) == expected)
    }

    @Test("a list said with pauses inside one window is still laid out")
    func pausedListInOneWindow() async {
        let heard = timed(
            "First we fix the build. Second we review the change. Third we ship it.",
            pauses: [4: 1_200, 9: 1_200])
        #expect(await written([heard]) == "- We fix the build\n- We review the change\n- We ship it")
    }
}

@Suite("Splitting a long text into parts")
struct TextPartsTests {
    private static let sentence = "the worker reads the queue and writes the result to the store."

    private static func words(_ count: Int, stopped: Bool) -> [String] {
        let words = sentence.split(separator: " ").map(String.init)
        return (0..<count).map {
            let word = words[$0 % words.count]
            return stopped ? word : word.replacingOccurrences(of: ".", with: "")
        }
    }

    @Test("a text no longer than one part is one part", arguments: [1, 40, TextParts.longest])
    func shortText(count: Int) {
        #expect(TextParts.standard.ranges(of: Self.words(count, stopped: true)) == [0..<count])
        #expect(TextParts.standard.ranges(of: []).isEmpty)
    }

    @Test("parts cover every word once, none is too long, and each ends at a sentence end where there is one")
    func partsEndSentences() {
        for count in stride(from: 151, through: 2_200, by: 37) {
            let words = Self.words(count, stopped: true)
            let ranges = TextParts.standard.ranges(of: words)
            #expect(ranges.flatMap(Array.init) == Array(0..<count))
            #expect(ranges.allSatisfy { $0.count <= TextParts.longest && !$0.isEmpty })
            #expect(ranges.dropLast().allSatisfy { words[$0.upperBound - 1].hasSuffix(".") })
        }
    }

    @Test("a text with no marks is cut where a clause opens, and one with no clause by length")
    func unmarkedText() {
        let clause = "the job reads the queue and it writes the result to the store".split(separator: " ")
        let words = (0..<400).map { String(clause[$0 % clause.count]) }
        let ranges = TextParts.standard.ranges(of: words)
        #expect(ranges.dropFirst().allSatisfy { words[$0.lowerBound] == "and" })
        let plain = TextParts.standard.ranges(of: Array(repeating: "word", count: 400))
        #expect(plain.map(\.count) == [150, 150, 100])
    }

    @Test("sentence by sentence, each part ends at the first sentence end past its least length")
    func sentenceParts() {
        let words = WordTokens.words("We ship it. It works well. Then we rest", .display)
        #expect(TextParts.sentences(ofAtLeast: 1).ranges(of: words) == [0..<3, 3..<6, 6..<9])
        #expect(TextParts.sentences(ofAtLeast: 4).ranges(of: words) == [0..<6, 6..<9])
        #expect(TextParts.sentences(ofAtLeast: 1).finished(in: words) == [0..<3, 3..<6])
        #expect(TextParts.sentences(ofAtLeast: 1).ranges(of: ["one", "two"]) == [0..<2])
    }

    /// Every length of a text is what the speaker has said so far, and the whole is what they said by the release.
    @Test("a part finished while speaking is the part the whole text is cut into")
    func finishedPartsStay() {
        let whole = Self.words(700, stopped: true)
        let ranges = TextParts.standard.ranges(of: whole)
        #expect(ranges.count > 4)
        var most = 0
        for count in 1..<whole.count {
            let finished = TextParts.standard.finished(in: Array(whole[..<count]))
            #expect(finished.elementsEqual(ranges.prefix(finished.count)))
            most = max(most, finished.count)
        }
        #expect(most == ranges.count - 1)
        #expect(TextParts.standard.finished(in: Self.words(700, stopped: false)).isEmpty)
    }

    @Test("each part keeps the scores and times of its own words")
    func partsKeepTheirWords() {
        let words = ["one", "two", "three", "four"].enumerated().map { index, word in
            TranscribedWord(
                text: word, confidence: 0.2 * Double(index + 1), start: .milliseconds(index * 400),
                end: .milliseconds(index * 400 + 300))
        }
        let whole = Transcription(
            text: "one two three four",
            segments: [
                TranscriptionSegment(
                    text: "one two three four", start: .zero, end: .milliseconds(1_600), words: words)
            ])
        let parts = whole.parts([0..<2, 2..<4])
        #expect(parts.map(\.text) == ["one two", "three four"])
        #expect(parts.map { $0.segments.flatMap(\.words) } == [Array(words[..<2]), Array(words[2...])])
        #expect(Transcription(text: "one two").parts([0..<1, 1..<2]).allSatisfy { $0.segments.isEmpty })
    }
}

@Suite("Finding the pauses in the tidied text")
struct PausedPlacesTests {
    private func cut(_ tidied: String, saying text: String, pausedBefore: [Int: Duration]) -> [String] {
        PausedPlaces(in: Transcription(text: text), joints: pausedBefore, atLeast: .seconds(0.8))
            .cut(tidied, saying: WordTokens.words(text, .display), from: 0).map(\.text)
    }

    @Test("a pause is found again after the tidier changed the words around it")
    func pauseSurvivesTidying() {
        #expect(
            cut(
                "We shipped it. The next step is billing.",
                saying: "um we shipped it the next step is billing", pausedBefore: [4: .seconds(2)])
                == ["We shipped it.", "The next step is billing."])
    }

    @Test("a pause before a word the tidier removed, or inside its own layout, cuts nothing")
    func pauseWithNoPlace() {
        #expect(
            cut("We shipped it.", saying: "we um shipped it", pausedBefore: [1: .seconds(2)]) == [
                "We shipped it."
            ])
        #expect(
            cut("- Milk\n- Eggs", saying: "milk eggs", pausedBefore: [1: .seconds(2)]) == ["- Milk\n- Eggs"])
    }

    @Test("only a gap of the sentence pause or longer is a place")
    func shortGaps() {
        let heard = timed("one two three", pauses: [0: 700, 1: 900])
        #expect(
            PausedPlaces(in: heard, joints: [:], atLeast: .seconds(0.8)).pauses == [2: .milliseconds(900)])
    }
}
