import Foundation
import Testing

@testable import UttrflowCore
@testable import UttrflowPipeline

/// The joined text of pieces the tidier has already finished, laid out for one destination.
private func joined(_ pieces: [String], _ destination: Destination) -> String {
    PieceJoiner.laidOut(pieces, under: .standard(for: destination))
}

/// The pieces as recognised windows, one after another.
private func windows(_ pieces: [String]) -> [HeardWindow] {
    pieces.map {
        HeardWindow(heard: Transcription(text: $0), corrected: .unchanged($0), span: .zero..<(.zero))
    }
}

/// The windows as the one text they are tidied as.
private func whole(_ pieces: [String], _ destination: Destination = .document) -> HeardWhole {
    PieceJoiner.whole(
        windows(pieces), under: .standard(for: destination),
        going: Situation(app: .unknown, insertion: .unknown, destination: destination))
}

/// The windows as one text, laid out at their joints as a dictation is once tidied; the message's own stop is the cleaner's.
private func wholeLaidOut(_ pieces: [String], _ destination: Destination) -> String {
    let heard = whole(pieces, destination)
    let text = heard.spoken.text
    let places = PausedPlaces(in: heard.spoken, joints: heard.spokenJoints, atLeast: .seconds(0.8))
    let cut = places.cut(text, saying: WordTokens.words(text, .display), from: 0)
    return PieceJoiner.laidOut(
        cut.map(\.text), under: .standard(for: destination), pauses: cut.map(\.pause))
}

@Suite("PieceJoiner lists")
struct PieceJoinerListTests {
    @Test("makes a list of a spoken sequence across pieces, where the place allows one")
    func listInADocument() {
        let text = joined(
            ["First, we need to fix the build.", "Second, we should review the PR.", "Third, ship it."],
            .document)
        #expect(text == "- We need to fix the build\n- We should review the PR\n- Ship it")
    }

    @Test("counts a list in cardinals as readily as in ordinals")
    func cardinalList() {
        #expect(
            joined(["One, fix the build.", "Two, review the PR."], .email)
                == "- Fix the build\n- Review the PR")
    }

    @Test("reads the number of an item through the word that announces it")
    func numberedList() {
        #expect(
            joined(["Number one, fix the build.", "Number two, review the PR."], .document)
                == "- Fix the build\n- Review the PR")
        #expect(
            joined(["Point one, fix the build.", "Point two, review the PR."], .document)
                == "- Fix the build\n- Review the PR")
    }

    @Test("reads a marker split by a pause once, as the one marker it is")
    func markerSplitAcrossPieces() {
        #expect(
            joined(["Number", "one, fix the build.", "Number two, review the PR."], .document)
                == "- Fix the build\n- Review the PR")
    }

    @Test("keeps an item body across pieces and ends the list before a closing sentence")
    func sequenceWordOnItsOwnPiece() {
        let text = joined(
            ["Step 1", "Unplug it.", "and keep holding it.", "Step 2", "Plug it in.", "Done."],
            .document)
        #expect(text == "- Unplug it and keep holding it\n- Plug it in\n\nDone.")
    }

    @Test("recognizes numeric ordinal list markers")
    func numericOrdinalList() {
        #expect(
            joined(["1st, clean the data.", "2nd, train the model.", "3rd, evaluate it."], .document)
                == "- Clean the data\n- Train the model\n- Evaluate it")
    }

    @Test("leaves the list prose where the place has no lists")
    func chatKeepsProse() {
        let pieces = ["First, we need to fix the build.", "Second, we should review the PR."]
        #expect(
            joined(pieces, .messaging)
                == "First, we need to fix the build.\n\nSecond, we should review the PR.")
        #expect(
            joined(pieces, .spreadsheet)
                == "First, we need to fix the build. Second, we should review the PR.")
    }

    @Test("ordinal paragraph layout is independent of where pieces are cut")
    func ordinalParagraphsIgnorePieceCuts() {
        let layouts = [
            ["We need a plan. First, finish onboarding. Second, fix login. Third, review design."],
            ["We need a plan. First, finish onboarding.", "Second, fix login. Third, review design."],
            ["We need a plan. First, finish onboarding. Second, fix login.", "Third, review design."],
            ["We need a plan.", "First, finish onboarding. Second, fix login. Third, review design."],
        ].map { joined($0, .messaging) }

        #expect(layouts.allSatisfy { $0 == layouts[0] })
        #expect(
            layouts[0]
                == "We need a plan. First, finish onboarding.\n\nSecond, fix login.\n\nThird, review design.")
    }

    @Test("ordinal list layout is independent of where pieces are cut")
    func ordinalListsIgnorePieceCuts() {
        let layouts = [
            ["First, finish onboarding. Second, fix login. Third, review design."],
            ["First, finish onboarding.", "Second, fix login. Third, review design."],
            ["First, finish onboarding. Second, fix login.", "Third, review design."],
        ].map { joined($0, .document) }

        #expect(layouts.allSatisfy { $0 == layouts[0] })
        #expect(layouts[0] == "- Finish onboarding\n- Fix login\n- Review design")
    }

    @Test(
        "lays out a spoken sequence the same at every cut between its sentences",
        arguments: [Destination.document, .messaging, .email],
        [
            ["We need a plan.", "First, finish onboarding.", "Second, fix login.", "Third, review design."],
            ["First, milk.", "Second, eggs."],
            ["First place went to Sam.", "Second place went to Priya.", "Third place went to Lee."],
            ["There are two things to do.", "First, fix the build.", "Second, review the PR."],
            ["Second, review the PR.", "Third, ship it."],
        ])
    func sequenceLayoutHoldsAtEveryCut(destination: Destination, sentences: [String]) {
        let cuts = (0..<(1 << (sentences.count - 1))).map { mask in
            sentences.indices.dropFirst().reduce(into: [sentences[0]]) { pieces, index in
                if mask & (1 << (index - 1)) != 0 {
                    pieces.append(sentences[index])
                } else {
                    pieces[pieces.count - 1] += " " + sentences[index]
                }
            }
        }
        let layouts = Set(cuts.map { joined($0, destination) })
        #expect(layouts.count == 1, "\(layouts)")
    }

    @Test("keeps the prose a list is introduced with, above the items")
    func leadInStaysProse() {
        let text = joined(
            ["There are two things to do.", "First, fix the build.", "Second, review the PR."], .document)
        #expect(text == "There are two things to do.\n- Fix the build\n- Review the PR")
    }

    @Test("keeps a bullet line break that begins a paused piece")
    func bulletBreakAtPieceHead() {
        #expect(
            joined(["Agenda", "\n- budget", "\n- hiring", "\n- roadmap"], .document)
                == "Agenda\n- Budget\n- Hiring\n- Roadmap")
    }

    @Test("puts a bullet that opens a paused piece, written without its break, on its own line")
    func bulletWithoutBreakAtPieceHead() {
        #expect(
            joined(["Agenda", "- budget", "- hiring", "- roadmap"], .document)
                == "Agenda\n- Budget\n- Hiring\n- Roadmap")
    }

    @Test("one sequence word is prose, however plainly it counts")
    func oneItemIsProse() {
        #expect(
            joined(["First, we fix the build.", "Then we ship it."], .document)
                == "First, we fix the build. Then we ship it.")
    }

    @Test("a sentence after a complete sequence closes the list as its own paragraph")
    func sentenceAfterSequenceClosesList() {
        let text = joined(
            ["First, fix the build.", "Second, review the PR.", "And then the other thing."], .document)
        #expect(text == "- Fix the build\n- Review the PR\n\nAnd then the other thing.")
    }

    @Test("a sequence that does not start at one is prose, since the first item is not a piece")
    func sequenceMustStartAtOne() {
        #expect(
            joined(["Second, review the PR.", "Third, ship it."], .document)
                == "Second, review the PR.\n\nThird, ship it.")
    }

    @Test("an item naming a thing rather than saying something about it is prose")
    func bareNounsAreProse() {
        #expect(joined(["First, milk.", "Second, eggs."], .document) == "First, milk.\n\nSecond, eggs.")
        #expect(
            joined(["First, the milk and the eggs.", "Second, the bread."], .document)
                == "First, the milk and the eggs.\n\nSecond, the bread.")
    }

    @Test("keeps ordinal subjects and decimal points in prose")
    func ordinalAndDecimalSubjectsAreProse() {
        #expect(
            joined(["First place went to Sam.", "Second place went to Priya."], .document)
                == "First place went to Sam. Second place went to Priya.")
        #expect(
            joined(["I came first. Second place is fine."], .document)
                == "I came first. Second place is fine.")
        #expect(
            joined(["I came first. Third time is fine."], .document)
                == "I came first. Third time is fine.")
        #expect(
            joined(["Point one seconds of lag is fine.", "Point two seconds is not."], .document)
                == "Point one seconds of lag is fine. Point two seconds is not.")
    }

    /// "One person came" counts the people; a bare cardinal announces an item only where the speaker set it off, and an ordinal never counts.
    @Test("a bare cardinal counting what follows it is prose, however the pieces line up")
    func anAmountIsNotAnItem() {
        #expect(
            joined(["One person came to the review.", "Two people left before the end."], .document)
                == "One person came to the review. Two people left before the end.")
        #expect(
            joined(["One hundred people came.", "Two hundred left."], .document)
                == "One hundred people came. Two hundred left.")
        #expect(
            joined(["One bug is still open.", "Two tests are still red."], .document)
                == "One bug is still open. Two tests are still red.")
    }

    @Test("continues an ordered list when a later ordinal has no spoken mark")
    func unmarkedLaterOrdinalContinuesList() {
        #expect(
            joined(["First, buy milk.", "second call mom."], .document)
                == "- Buy milk\n- Call mom")
    }

    @Test("an announcing word says an item as plainly as the mark does")
    func announcedItemNeedsNoMark() {
        #expect(
            joined(["Number one fix the build.", "Number two review the PR."], .document)
                == "- Fix the build\n- Review the PR")
    }

    @Test("counts ordinals and cardinals as different sequences, so a mixed one is prose")
    func mixedSequenceIsProse() {
        #expect(
            joined(["First, fix the build.", "Two, review the PR."], .document)
                == "First, fix the build. Two, review the PR.")
    }
}

@Suite("PieceJoiner paragraphs")
struct PieceJoinerParagraphTests {
    @Test("turns spoken layout commands at a piece boundary into layout")
    func layoutCommandsAtPieceBoundary() {
        #expect(
            joined(["Guide.", "New paragraph the next review is Friday."], .email)
                == "Guide.\n\nThe next review is Friday.")
        #expect(
            joined(["Guide.", "Bullet point who owns the icon refresh"], .document)
                == "Guide.\n- Who owns the icon refresh")
        #expect(
            joined(["Guide.", "Bullet point, do we need support team?"], .document)
                == "Guide.\n- Do we need support team?")
    }

    @Test("recognizes punctuation between the words of a layout command at a piece boundary")
    func punctuatedLayoutCommandsAtPieceBoundary() {
        #expect(
            joined(["Guide.", "New. Paragraph open questions."], .email)
                == "Guide.\n\nOpen questions.")
        #expect(
            joined(["Guide.", "New, line check the build."], .email)
                == "Guide.\nCheck the build.")
    }

    @Test("breaks a line in a place that runs the text only where the speaker asked for one")
    func executingPlaceGetsOnlySpokenLines() {
        let topics = ["List the files.", "Then we can talk about lunch plans tomorrow."]
        for destination in Destination.allCases {
            let consequence = DestinationFormatter.standard(for: destination).consequence
            guard consequence == .executes else { continue }
            let unasked = joined(topics, destination)
            #expect(!unasked.contains("\n"), "\(destination)")
            #expect(joined(["ls new line", "pwd"], destination) == "ls\npwd", "\(destination)")
        }
    }

    @Test("does not capitalize the next piece when a layout command ends its piece")
    func layoutCommandWithoutBodyInItsPiece() {
        #expect(
            joined(["Guide.", "New paragraph", "open questions."], .email)
                == "Guide.\n\nopen questions.")
        #expect(
            wholeLaidOut(["First item new line", "second item"], .document)
                == "First item\nsecond item")
    }

    @Test("nests a sub bullet said across a seam under the item above it")
    func subBulletAcrossSeam() {
        #expect(
            wholeLaidOut(["- Fruit", "sub bullet apples"], .document)
                == "- Fruit\n  - Apples")
        #expect(
            wholeLaidOut(["1. Fruit", "sub bullet apples"], .document)
                == "1. Fruit\n   - Apples")
    }

    @Test("keeps a named new line at the end of a piece as words")
    func mentionedLineCommandAtPieceEnd() {
        #expect(
            wholeLaidOut(["Please add a new line.", "Of products to the catalogue."], .document)
                == "Please add a new line of products to the catalogue.")
        #expect(
            wholeLaidOut(["We launched a new line.", "Of shoes last spring."], .document)
                == "We launched a new line of shoes last spring.")
        #expect(
            wholeLaidOut(["The product line", "Is growing fast."], .document)
                == "The product line is growing fast.")
    }

    @Test("opens a paragraph where the next piece opens a topic")
    func topicWordStartsAParagraph() {
        #expect(
            joined(["Thanks for the update.", "Also, I'll send the deck tomorrow."], .email)
                == "Thanks for the update.\n\nAlso, I'll send the deck tomorrow.")
        #expect(
            joined(["We shipped the build.", "Moving on to the release notes."], .document)
                == "We shipped the build.\n\nMoving on to the release notes.")
        #expect(
            joined(["That is the plan.", "Okay so the other thing is the schema."], .document)
                == "That is the plan.\n\nOkay so the other thing is the schema.")
    }

    @Test("joins with a space where the next piece carries the same thought on")
    func plainContinuationIsASpace() {
        #expect(
            joined(["The build passed.", "We can ship it this afternoon."], .document)
                == "The build passed. We can ship it this afternoon.")
    }

    @Test("never breaks a line in a cell")
    func spreadsheetStaysOnOneLine() {
        #expect(
            joined(["Thanks for the update.", "Also, the deck is ready."], .spreadsheet)
                == "Thanks for the update. Also, the deck is ready.")
    }

    @Test("leaves a place that keeps the speaker's own line breaks to join with a space")
    func codeJoinsWithASpace() {
        #expect(
            joined(["let total = 0", "Next, we sum the rows"], .codeEditor)
                == "let total = 0 Next, we sum the rows")
    }
}

@Suite("PieceJoiner pauses")
struct PieceJoinerPauseTests {
    private let sentences = [
        "We shipped the sync fix.", "The retry service now backs off.", "Billing is next.",
    ]

    private func laid(_ pieces: [String], pauses: [Double], _ destination: Destination = .email) -> String {
        PieceJoiner.laidOut(
            pieces, under: .standard(for: destination), pauses: pauses.map { .seconds($0) })
    }

    @Test("sets a new subject apart after a pause well past the usual one")
    func longPauseBreaksParagraph() {
        #expect(
            laid(sentences, pauses: [0, 0.9, 2.5])
                == "We shipped the sync fix. The retry service now backs off.\n\nBilling is next.")
    }

    @Test("leaves a pause no longer than the usual one as a space")
    func ordinaryPauseKeepsSpace() {
        #expect(
            laid(sentences, pauses: [0, 1.0, 1.2])
                == "We shipped the sync fix. The retry service now backs off. Billing is next.")
    }

    @Test("takes a lone long pause as a new subject")
    func loneLongPause() {
        #expect(
            laid(Array(sentences.prefix(2)), pauses: [0, 2.0])
                == "We shipped the sync fix.\n\nThe retry service now backs off.")
    }

    @Test("needs the sentence before the pause to have ended")
    func midSentencePauseKeepsSpace() {
        #expect(
            laid(["We shipped the sync fix and", "the retry service now backs off."], pauses: [0, 3.0])
                == "We shipped the sync fix and the retry service now backs off.")
    }

    @Test("keeps a place that holds one line to one line")
    func singleLinePlace() {
        #expect(
            laid(Array(sentences.prefix(2)), pauses: [0, 3.0], .spreadsheet)
                == "We shipped the sync fix. The retry service now backs off.")
    }

    @Test("reads the pause at a joint from the quiet either side of it")
    func joinSumsTheQuietEitherSide() {
        func window(_ text: String, leading: Int, trailing: Int) -> HeardWindow {
            HeardWindow(
                heard: Transcription(
                    text: text, leadingSilence: .milliseconds(leading),
                    trailingSilence: .milliseconds(trailing)),
                corrected: .unchanged(text), span: .zero..<(.zero))
        }
        let whole = PieceJoiner.whole(
            [
                window("We shipped the sync fix.", leading: 200, trailing: 1_200),
                window("Billing is next.", leading: 1_100, trailing: 300),
            ],
            under: .standard(for: .email), going: .unknown)
        #expect(whole.spokenJoints == [5: .milliseconds(2_300)])
    }
}

@Suite("PieceJoiner restatements")
struct PieceJoinerRestatementTests {
    @Test("drops the half the speaker replaced when the correction straddles the cut")
    func restatementAcrossTheCut() {
        #expect(joined(["Let's meet at four.", "No, sorry, at five."], .document) == "Let's meet at five.")
    }

    @Test("keeps a seam restatement when self-corrections are switched off")
    func selfCorrectionOffKeepsBothPieces() {
        let pieces = ["We shipped the build on Monday.", "Actually shipped the build on Tuesday."]
        let steps = CleaningSteps.default.setting(.selfCorrection, isOn: false)

        #expect(joined(pieces, .document) == "We shipped the build on Tuesday.")
        #expect(
            PieceJoiner.laidOut(pieces, under: .standard(for: .document), steps: steps)
                == "We shipped the build on Monday. Actually shipped the build on Tuesday.")
    }

    @Test("matches two numbers across the cut the way the pass does inside one piece")
    func numbersAcrossTheCut() {
        #expect(joined(["Coffee at 2.", "Actually 3."], .document) == "Coffee at 3.")
    }

    @Test("drops a replaced phrase when its correction trigger ends the previous piece")
    func triggerAtEndOfPreviousPiece() {
        #expect(
            wholeLaidOut(["Let's move it to Tuesday no wait", "Wednesday afternoon"], .document)
                == "Let's move it to Wednesday afternoon")
        #expect(
            wholeLaidOut(["Let's move it to Tuesday sorry", "Wednesday afternoon"], .document)
                == "Let's move it to Wednesday afternoon")
        #expect(
            wholeLaidOut(["Let's move it to Tuesday I mean", "Wednesday afternoon"], .document)
                == "Let's move it to Wednesday afternoon")
    }

    @Test("keeps a trailing apology when the next piece does not restate the phrase")
    func trailingSorryIsAnApology() {
        #expect(
            wholeLaidOut(["I am sorry.", "Thank you for waiting"], .document)
                == "I am sorry. Thank you for waiting")
    }

    @Test("keeps both halves when the piece after the trigger says something else")
    func unmatchedTriggerKeepsEverything() {
        #expect(
            joined(["The build passed.", "Actually I should check the tests."], .document)
                == "The build passed. Actually I should check the tests.")
    }

    /// Only a trigger phrase marks a correction; a phrase said twice over is a list far more often. See `Docs/cleanup.md`.
    @Test("keeps both pieces when the second repeats a phrase with no trigger at all")
    func untriggeredRepeatKeepsEverything() {
        #expect(
            joined(["Let's meet on tuesday.", "On wednesday afternoon."], .document)
                == "Let's meet on tuesday. On wednesday afternoon.")
        #expect(
            joined(["I like tea.", "I like coffee, both are fine."], .document)
                == "I like tea. I like coffee, both are fine.")
    }

    /// The seam drops the previous piece's stop before matching, so a trigger-headed list reaches across a sentence the pass would not.
    @Test("keeps both pieces when the trigger heads a list rather than a correction")
    func triggerHeadedListAcrossTheCut() {
        #expect(
            joined(["I said no to the offer.", "No to the meeting."], .document)
                == "I said no to the offer. No to the meeting.")
        #expect(
            joined(["Say sorry to John.", "Sorry to Marcy too."], .document)
                == "Say sorry to John. Sorry to Marcy too.")
    }

    /// The seam has no sentence to stop the match, so the pair rule is what keeps the first answer's item whole.
    @Test("keeps both pieces when the trigger answers the head the piece before used")
    func triggerAnsweringAnotherHeadAcrossTheCut() {
        #expect(
            joined(["I said yes to the offer.", "No to the meeting."], .document)
                == "I said yes to the offer. No to the meeting.")
        #expect(
            joined(["Say thanks to John.", "Sorry to Marcy too."], .document)
                == "Say thanks to John. Sorry to Marcy too.")
    }

    @Test("never opens a paragraph on a piece whose opening it swallowed")
    func aRestatementIsNeverAParagraph() {
        #expect(
            joined(["We ship on the third.", "No, sorry, on the fourth."], .document)
                == "We ship on the fourth.")
    }

    /// A middle piece that is only a restatement word should not crash the joiner when the next piece opens with a number.
    @Test("does not crash when the middle piece is only a restatement word before a number")
    func restatementWordAsOnlyMiddlePiece() {
        #expect(joined(["Lets meet at two.", "actually", "three."], .document) == "Lets meet at three.")
    }
}

@Suite("The windows of one dictation as one text")
struct PieceJoinerWholeTests {
    @Test("a lone window is its own whole")
    func onePiece() {
        #expect(whole(["Ship it."]).spoken.text == "Ship it.")
        #expect(whole(["On my way"], .messaging).spoken.text == "On my way")
    }

    @Test("no windows, or none with words, join to nothing", arguments: [[String](), [" ", ""]])
    func noPieces(pieces: [String]) {
        #expect(whole(pieces).heard.text.isEmpty)
        #expect(whole(pieces).joints.isEmpty)
    }

    @Test("carries the first window's language, and every segment timed on the recording's clock")
    func heardIsTheWholeDictation() {
        func window(_ text: String, _ code: LanguageCode, from start: Int, lasting: Int) -> HeardWindow {
            let word = TranscribedWord(
                text: text, confidence: 0.4, start: .milliseconds(100), end: .milliseconds(500))
            return HeardWindow(
                heard: Transcription(
                    text: text, detectedLanguage: .init(code: code, confidence: 1),
                    segments: [
                        TranscriptionSegment(text: text, start: .zero, end: .seconds(lasting), words: [word])
                    ], audioDuration: .seconds(lasting)),
                corrected: .unchanged(text), span: .seconds(start)..<(.seconds(start + lasting)))
        }
        let heard = PieceJoiner.whole(
            [window("One.", .hindi, from: 0, lasting: 1), window("Two.", .english, from: 1, lasting: 2)],
            under: .standard(for: .document), going: .unknown
        ).heard
        #expect(heard.text == "One. Two.")
        #expect(heard.detectedLanguage?.code == .hindi)
        #expect(heard.segments.map(\.start) == [.zero, .seconds(1)])
        #expect(heard.segments.flatMap(\.words).map(\.start) == [.milliseconds(100), .milliseconds(1_100)])
        #expect(heard.segments.flatMap(\.words).allSatisfy { $0.confidence == 0.4 })
        #expect(heard.audioDuration == .seconds(3))
    }

    @Test("moves each correction's words past the windows before it, and keeps the marks around them")
    func correctionsShift() {
        let correction = DictationCorrection(
            heard: "cubernetes", wrote: "Kubernetes", wordRange: 1..<2, entryID: UUID(),
            reason: .unknown("dictionary"), heardConfidence: 0.3)
        let said = "second cubernetes, restarts"
        let heard = PieceJoiner.whole(
            windows(["first we deploy it."]) + [
                HeardWindow(
                    heard: Transcription(text: said),
                    corrected: DictationCorrection.applying([correction], to: said), span: .zero..<(.zero))
            ], under: .standard(for: .document), going: .unknown)
        #expect(heard.corrected.corrections.map(\.wordRange) == [5..<6])
        #expect(heard.heard.text == "first we deploy it. second cubernetes, restarts")
        #expect(heard.spoken.text == "first we deploy it. second Kubernetes, restarts")
    }

    @Test("a correction across a joint takes both halves, and leaves no place for a pause inside it")
    func correctionAcrossAJoint() {
        let crossing = DictationCorrection(
            heard: "utter flow", wrote: "Uttrflow", wordRange: 1..<3, entryID: UUID(),
            reason: .unknown("dictionary"), heardConfidence: 0.3)
        let heard = whole(["open utter", "flow and", "ship it"])
        let corrected = heard.correcting([crossing])
        #expect(corrected.spoken.text == "open Uttrflow and ship it")
        #expect(corrected.spokenJoints.keys.sorted() == [3])
        #expect(heard.correcting([]).spoken.text == "open utter flow and ship it")
    }

    @Test("a correction across a joint, already written with the marks around its words, keeps them once")
    func correctionAcrossAJointKeepsItsMarksOnce() {
        let heard = whole(["open utter", "flow."])
        let crossing = DictationCorrection(
            heard: "utter flow", wrote: "Uttrflow", wordRange: 1..<3, entryID: UUID(),
            reason: .unknown("dictionary"), heardConfidence: 0.3)
        let written = DictationCorrection.applying([crossing], to: heard.heard.text).corrections
        #expect(written.map(\.wrote) == ["Uttrflow."])
        #expect(heard.correcting(written).spoken.text == "open Uttrflow.")
    }
}

@Suite("A joint between windows never ends a sentence; a stop heard there stays unless the sentence runs on")
struct PieceJoinerSeamTests {
    @Test("puts no stop at an unstopped joint, and keeps the ones the recogniser heard")
    func keepsOnlyHeardStops() {
        #expect(
            whole(["I left the office", "The traffic is bad", "I will be late"], .messaging).spoken.text
                == "I left the office the traffic is bad I will be late")
        #expect(
            whole(["I left the office.", "The traffic is bad.", "I will be late"], .messaging).spoken.text
                == "I left the office. The traffic is bad. I will be late")
    }

    @Test("keeps a question mark at a seam rather than adding a stop after it")
    func keepsAQuestionMarkAtASeam() {
        let heard = whole(["Can you bring the charger?", "I am running late"], .messaging)

        #expect(heard.spoken.text == "Can you bring the charger? I am running late")
    }

    @Test(
        "puts no stop at a joint wherever the words go",
        arguments: [Destination.plain, .document, .email, .messaging])
    func noPlaceAddsAStop(destination: Destination) {
        let heard = whole(["I left the office", "I will be late"], destination)

        #expect(heard.spoken.text == "I left the office I will be late")
    }

    @Test(
        "takes a stop off every seam where the place never has one",
        arguments: [Destination.codeEditor, .spreadsheet])
    func strippedSeamsWherePlacesNeverStop(destination: Destination) {
        let heard = whole(["git status.", "git diff."], destination)

        #expect(heard.spoken.text == "git status git diff.")
    }

    /// A pause is not a sentence end, and the live path's words are supposed to match the one-shot result.
    @Test("adds no stop where the next piece opens on a phrase that continues the sentence")
    func mdSentenceSeamTakesNoStop() {
        let heard = whole(["We moved the review", "To Thursday because the room was taken"], .document)

        #expect(heard.spoken.text == "We moved the review to Thursday because the room was taken")
    }

    @Test("lowers a recognizer sentence capital across a run-on seam")
    func lowersCapitalAtRunOnSeam() {
        let heard = whole(["We moved the review to", "The next slot works"], .document)

        #expect(heard.spoken.text == "We moved the review to the next slot works")
    }

    @Test(
        "lowers a recognizer capital on a pronoun or verb that opens the clause after a run-on seam",
        arguments: [
            ("I called the supplier this morning and", "They said the parts ship on Friday", "they said"),
            ("I called the supplier this morning and", "We agreed on a price", "we agreed"),
            ("The review moved because", "She was out sick", "she was"),
        ])
    func lowersClauseOpeningAtRunOnSeam(first: String, next: String, expected: String) {
        let heard = whole([first, next], .document)

        #expect(heard.spoken.text.lowercased().contains(expected))
        let opening = next.prefix(while: \.isLetter)
        #expect(!heard.spoken.text.contains(" " + opening))
    }

    @Test(
        "preserves recognizer capitalization for names at run-on seams",
        arguments: [
            ("Thanks to.", "Marcus for the help.", "Thanks to Marcus for the help."),
            ("He works for.", "Microsoft in Seattle.", "He works for Microsoft in Seattle."),
            ("Send it to.", "Sam and Priya.", "Send it to Sam and Priya."),
            ("The email came from.", "Alice.", "The email came from Alice."),
            ("The report is for.", "Acme Corp.", "The report is for Acme Corp."),
            ("I spoke to.", "Maria about it yesterday.", "I spoke to Maria about it yesterday."),
            ("She works at.", "Google.", "She works at Google."),
            ("I will see you in.", "Boston next week.", "I will see you in Boston next week."),
        ])
    func preservesNameCapitalAtRunOnSeam(first: String, next: String, expected: String) {
        let heard = whole([first, next], .document)

        #expect(heard.spoken.text == expected)
    }

    @Test("preserves a name whether or not the recognizer inserted a seam stop")
    func preservesNameWithAndWithoutRecognizerStop() {
        #expect(
            whole(["Thanks to.", "Marcus for the help."]).spoken.text == "Thanks to Marcus for the help.")
        #expect(whole(["Thanks to", "Marcus for the help."]).spoken.text == "Thanks to Marcus for the help.")
    }

    @Test("keeps a name capitalized when a sentence is cut at every word boundary")
    func preservesNameAcrossEveryWordBoundary() {
        let words = "I spoke to Marcus about it yesterday.".split(separator: " ").map(String.init)

        for boundary in 1..<words.count {
            let before = words[..<boundary].joined(separator: " ")
            let after = words[boundary...].joined(separator: " ")
            #expect(whole([before, after]).spoken.text == words.joined(separator: " "))
            #expect(whole([before + ".", after]).spoken.text.contains("Marcus"))
        }
    }

    @Test("keeps protected first word casing across a run-on seam")
    func keepsProtectedCaseAtRunOnSeam() {
        #expect(
            whole(["We moved the review to", "I called John"]).spoken.text
                == "We moved the review to I called John")
    }

    /// An infinitive opens a sentence as readily as it continues one, so it is no evidence either way.
    @Test("keeps a heard stop where the next window opens on an infinitive")
    func infinitiveAtASeamStillStops() {
        let pieces = ["I finished the draft.", "To be honest it took all day"]
        #expect(whole(pieces).spoken.text == pieces.joined(separator: " "))
    }

    @Test("keeps a sentence stop between adjacent digit groups")
    func digitGroupsAfterSentenceStopStaySeparate() {
        let heard = whole(["It costs 20.", "30 people came."], .messaging)

        #expect(heard.spoken.text == "It costs 20. 30 people came.")
    }

    @Test("joins digit groups across a cut without a sentence stop")
    func digitGroupsWithoutSentenceStopRunOn() {
        #expect(whole(["Call me at 555", "123"]).spoken.text == "Call me at 555 123")
    }

    /// A fronted phrase opens a sentence, and only a preposition a speaker never fronts counts as evidence.
    @Test("keeps a heard stop where the next window opens on a fronted phrase")
    func frontedPhraseAtASeamStillStops() {
        let pieces = ["The room was taken.", "In the morning we moved it"]
        #expect(whole(pieces).spoken.text == pieces.joined(separator: " "))
    }

    @Test(
        "joins a dependent clause opening to its main clause across a seam",
        arguments: ["When", "If", "Because", "Although"])
    func dependentClauseAtASeamRunsOn(subordinator: String) {
        let pieces = [
            "\(subordinator) the light was finally automated.", "The logbook was given to the town museum.",
        ]
        #expect(
            whole(pieces).spoken.text
                == "\(subordinator) the light was finally automated the logbook was given to the town museum."
        )
    }

    @Test("keeps a heard stop after a statement that starts with a wh-word")
    func whWordStatementAtASeamStillStops() {
        let pieces = ["What it showed was surprising.", "The board approved the report."]
        #expect(whole(pieces).spoken.text == pieces.joined(separator: " "))
    }

    /// A hard cut falls where the speaker never paused, which is most often inside a phrase.
    @Test(
        "takes back a stop heard after a word no sentence ends on",
        arguments: ["we moved the review to", "the room was taken and", "I spoke to the"])
    func unfinishedPieceTakesNoStop(text: String) {
        #expect(whole([text + ".", "Thursday works"]).spoken.text == text + " Thursday works")
    }

    @Test("keeps a heard stop after a sentence-final particle")
    func sentenceFinalParticleStillStops() {
        #expect(whole(["Turn it on.", "Again later"]).spoken.text == "Turn it on. Again later")
    }

    /// The seam of two whole utterances is still a sentence end, which is what #183 asked for.
    @Test("keeps a heard stop with no evidence either way")
    func seamWithNoEvidenceStillStops() {
        #expect(whole(["On my way.", "Be there soon"], .messaging).spoken.text == "On my way. Be there soon")
    }

    @Test("keeps separate figures apart when the second number has no currency")
    func keepsSeparateFiguresApart() {
        let heard = whole(["Room 400", "And 20 chairs"], .document)

        #expect(heard.spoken.text == "Room 400 and 20 chairs")
    }

    /// Invented numbers and codes said in groups; the 555 0100 to 0199 range is reserved for fiction.
    static let groupsAcrossPause = [
        "555 0100", "555 0142", "Call 555 0187", "415 555 0123", "Dial 0800 555 0150",
        "Order 7731 4402", "The code is QX 4417", "AB 123", "Card 1234 5678 9012 3456",
        "Ref ZK 2290 18", "PIN 0000 1111", "Room KT 404",
    ]

    /// Sentences that end on a number before one that opens on a number, which the group row joins.
    static let sentencesAcrossNumbers = [
        ("It costs 12.", "13 people came."), ("We sold 40.", "25 came back."),
        ("The score was 3.", "2 goals were late."), ("I counted 7.", "8 were missing."),
        ("Page 10.", "11 is blank."), ("She is 30.", "40 is next year."),
        ("We need 6.", "5 are here."), ("Gate 9.", "10 minutes to board."),
    ]

    @Test(
        "joins the groups of one spoken number or code at every cut the recogniser left unstopped",
        arguments: [Destination.document, .messaging, .plain, .email])
    func groupsAcrossPauseJoin(destination: Destination) {
        for text in Self.groupsAcrossPause {
            let words = text.split(separator: " ").map(String.init)
            for cut in 1..<words.count where words[cut - 1].allSatisfy({ $0.isNumber || $0.isUppercase }) {
                let pieces = [words[..<cut].joined(separator: " "), words[cut...].joined(separator: " ")]
                let heard = whole(pieces, destination)

                #expect(heard.spoken.text == text, "\(pieces) in \(destination)")
            }
        }
    }

    @Test("keeps the stop between two groups when the recogniser heard a question or an exclamation")
    func groupRowAbstainsOnQuestionOrExclamation() {
        for mark in ["?", "!"] {
            let pieces = ["It costs 12" + mark, "13 people came."]
            #expect(whole(pieces).spoken.text == pieces.joined(separator: " "))
        }
    }

    /// A stop the recogniser heard between two numbers ends the sentence.
    @Test("keeps the stop between a sentence that ends on a number and one that opens on a number")
    func groupRowKeepsAHeardStop() {
        for (first, next) in Self.sentencesAcrossNumbers {
            #expect(whole([first, next]).spoken.text == first + " " + next)
        }
    }
}

@Suite("PieceJoiner.laidOut with pieces that give it nothing to lay out")
struct PieceJoinerDegenerateTests {
    @Test(
        "returns the words of the pieces that hold any, and nothing for none",
        arguments: [
            ([String](), ""),
            ([""], ""),
            (["  ", "hello there"], "hello there"),
            (["hello there"], "hello there"),
            (["Hello.", "  "], "Hello."),
        ])
    func degenerate(pieces: [String], expected: String) {
        #expect(joined(pieces, .plain) == expected)
    }

    @Test(
        "keeps a piece that ends on a bare \"number\" or \"point\" with the piece that follows it",
        arguments: [
            (["first thing is number", "two is next"], "first thing is number two is next"),
            (["we agreed on item number"], "we agreed on item number"),
            (["number", "two"], "number two"),
            (["point", "five"], "point five"),
        ])
    func bareSequenceWord(pieces: [String], expected: String) {
        #expect(joined(pieces, .plain) == expected)
    }
}
