import Foundation
import Testing
import UttrflowAI
import UttrflowCore

@Suite("Sentence boundaries use the piece seam evidence inside a piece")
struct SentenceBoundaryPassTests {
    private func cleaned(_ text: String) -> String {
        CleaningPipeline.standard(
            for: .standard(for: .document), situation: .unknown
        ).run(Draft(text: text)).text
    }

    @Test(
        "repairs the reported in-piece false stops",
        arguments: [
            ("We need the. Final version of the contract", "We need the final version of the contract."),
            ("I stayed home. Because it was raining", "I stayed home because it was raining."),
            ("I finished the report. And sent it to Maria", "I finished the report and sent it to Maria."),
            ("We can meet on Monday. Or on Tuesday", "We can meet on Monday or on Tuesday."),
        ])
    func repairsFalseStops(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "takes back a stop before a conjunction whose words share the subject before it or hold no verb",
        arguments: [
            ("I finished the report. And emailed it to Sam", "I finished the report and emailed it to Sam."),
            ("I wanted to come. But missed the train", "I wanted to come, but missed the train."),
            ("Bring the slides. Or the handout", "Bring the slides or the handout."),
        ])
    func repairsStopBeforeSharedSubject(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "keeps a stop before a conjunction that opens a sentence with its own subject, and one a capital opens",
        arguments: [
            "I wanted to come. But my train was cancelled.",
            "The shop was closed. So we went home.",
            "I finished the report. And Maria sent it on.",
            "We can meet on Monday. Or we can wait a week.",
            "My manager. Wants the slides by noon.",
            "A new blade for the saw. And ask whether they stock rivets.",
        ])
    func keepsStopBeforeOwnSubject(text: String) {
        #expect(cleaned(text) == text)
    }

    @Test(
        "takes back a mark the recogniser wrote where the speaker only hesitated",
        arguments: [
            (
                "The lamp stays on until the... guests have left",
                "The lamp stays on until the guests have left."
            ),
            (
                "Baking takes longer but... The bread is better",
                "Baking takes longer but the bread is better."
            ),
            (
                "The bell rings twice. For the last lap of the race.",
                "The bell rings twice for the last lap of the race."
            ),
            (
                "You can swap seats. While the train is still empty.",
                "You can swap seats while the train is still empty."
            ),
            (
                "The parcel should arrive. On Friday unless the road is closed.",
                "The parcel should arrive on Friday unless the road is closed."
            ),
            ("We lock the shed. Before the storm comes.", "We lock the shed before the storm comes."),
            ("Rinse the brushes. In warm soapy water.", "Rinse the brushes in warm soapy water."),
            ("They quoted us an annual. Fee of 300 pounds.", "They quoted us an annual fee of 300 pounds."),
        ])
    func takesBackAHesitation(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "keeps a mark the words do not disprove",
        arguments: [
            "And then... nothing happened.",
            "He may still come... we can wait.",
            "The bell rings twice. For the last lap they ring it again.",
            "You can swap seats. While you wait I will buy the tickets.",
            "This one is the best. People love it.",
            "That works for me. In short, yes.",
            "The boat was early. By the time we docked it had gone.",
            "We lock the shed. Before the storm we bring the chairs in.",
            "We lock the shed. After the storm passes we open it again.",
        ])
    func keepsAMarkTheWordsAllow(text: String) {
        #expect(cleaned(text) == text)
    }

    @Test(
        "ends the item that runs into the next numbered marker, so the marker is not read as a date",
        arguments: [
            (
                "Okay so, to recap, we agreed on three things. 1. The launch moves to May 2. The budget stays flat. 3. Lena owns the plan.",
                "Okay so, to recap, we agreed on three things. 1. The launch moves to May. 2. The budget stays flat. 3. Lena owns the plan."
            ),
            (
                "We agreed on three things. 1. The launch moves to May 2. The budget stays flat.",
                "We agreed on three things. 1. The launch moves to May 2. The budget stays flat."
            ),
            (
                "The launch moves to May 2. The budget stays flat. 3. Lena owns the plan.",
                "The launch moves to May 2. The budget stays flat. 3. Lena owns the plan."
            ),
            (
                "We agreed on three things. 1. Ship on May 2. 2. Keep the budget flat. 3. Lena owns the plan.",
                "We agreed on three things. 1. Ship on May 2. 2. Keep the budget flat. 3. Lena owns the plan."
            ),
        ])
    func endsItemBeforeNumberedMarker(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "ends the step that runs into the next Step N: label, with or without a following step",
        arguments: [
            (
                "Step 1: open the settings Step 2: click save",
                "Step 1: open the settings. Step 2: click save."
            ),
            (
                "Step 1: open the app Step 2: sign in Step 3: click start",
                "Step 1: open the app. Step 2: sign in. Step 3: click start."
            ),
            (
                "Let us begin. Step 1: open the app Step 2: sign in",
                "Let us begin. Step 1: open the app. Step 2: sign in."
            ),
            (
                "Step 1:open the app Step 2:sign in Step 3:click start",
                "Step 1: open the app. Step 2: sign in. Step 3: click start."
            ),
            // A stop already there, a lone label and a step that is not in order are left alone.
            (
                "Step 1: open the settings. Step 2: click save.",
                "Step 1: open the settings. Step 2: click save."
            ),
            ("Take the next step 2: it is quick", "Take the next step 2: it is quick."),
            (
                "Step 1: open the settings Step 3: click save",
                "Step 1: open the settings Step 3: click save."
            ),
        ])
    func endsStepBeforeStepLabel(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "a numbered list that opens the dictation ends its first item before the second marker",
        arguments: [
            (
                "1. open the settings 2. click save",
                "1. Open the settings. 2. Click save."
            ),
            (
                "We agreed on it. 1. ship on may 2. keep the budget flat",
                "We agreed on it. 1. Ship on may 2. Keep the budget flat."
            ),
        ])
    func endsItemOfOpeningList(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "a capital A is the letter of a label, so it keeps its case and its comma",
        arguments: [
            ("Part A, part B, and part C are due Monday.", "Part A, part B, and part C are due Monday."),
            ("The answer is A, not B.", "The answer is A, not B."),
            ("Ask the question, then answer A, B, or C.", "Ask the question, then answer A, B, or C."),
            ("Grade A, grade B, and grade C eggs.", "Grade A, grade B, and grade C eggs."),
            ("Vitamin C, vitamin D, and vitamin A.", "Vitamin C, vitamin D, and vitamin A."),
            ("Option B, option A, or option C.", "Option B, option A, or option C."),
        ])
    func keepsALetterA(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test("the article a still loses the comma that splits it from its noun")
    func theArticleStillLosesItsComma() {
        #expect(cleaned("We went to a, store") == "We went to a store.")
    }

    @Test(
        "takes back a comma or stop inside a closed phrase",
        arguments: [
            ("We went to the, store", "We went to the store."),
            ("She put the keys on the, green table", "She put the keys on the green table."),
            ("A cup of, tea", "A cup of tea."),
            ("We went to, the store", "We went to the store."),
            ("I can. Finish it today", "I can finish it today."),
        ])
    func repairsClosedPhraseMarks(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "keeps a comma or stop that closes its phrase",
        arguments: [
            ("Hold on, the page is loading", "Hold on, the page is loading."),
            ("If you want me to, I will", "If you want me to, I will."),
            ("Yes, I can. Thanks", "Yes, I can. Thanks."),
        ])
    func keepsLegalMarks(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "repairs a stop after a word whose class leads into the next words",
        arguments: [
            (
                "We can ship it without any. Changes to the plan",
                "We can ship it without any changes to the plan."
            ),
            ("We walked through. The old town at night", "We walked through the old town at night."),
            ("We met during. The lunch break", "We met during the lunch break."),
        ])
    func repairsStopAfterLeadingWord(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "keeps a stop after a word that ends its sentence before a new clause",
        arguments: [
            (
                "A wide path will let a wheelbarrow through. The beds can stay as grass",
                "A wide path will let a wheelbarrow through. The beds can stay as grass."
            ),
            ("I know that. She left early", "I know that. She left early."),
            ("I want some. The shop is closed", "I want some. The shop is closed."),
        ])
    func keepsStopAfterSentenceEnd(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "keeps the stop after a stranded preposition or a greeting's address, and the next sentence's capital",
        .bug(id: 8106),
        arguments: [
            ("This is all I can think of. Thanks.", "This is all I can think of. Thanks."),
            ("It's about the people you work with. Thanks.", "It's about the people you work with. Thanks."),
            (
                "That is what I was looking for. See you soon.",
                "That is what I was looking for. See you soon."
            ),
            (
                "Hi all. Quick reminder that the office is closed.",
                "Hi all. Quick reminder that the office is closed."
            ),
            (
                "Thanks all. Quick reminder that the office is closed.",
                "Thanks all. Quick reminder that the office is closed."
            ),
            ("We need the color of. The sky at noon", "We need the color of the sky at noon."),
        ])
    func keepsStopAfterClosedClause(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test("keeps a subject-bearing independent sentence after the stop")
    func keepsIndependentSentence() {
        #expect(cleaned("I left. She arrived") == "I left. She arrived.")
    }

    @Test(
        "keeps the recogniser's stop before a subordinate clause that an imperative main clause completes",
        arguments: [
            (
                "Call me when you are outside and I will come down. if nobody answers leave it with the shop",
                "Call me when you are outside and I will come down. If nobody answers leave it with the shop."
            ),
            (
                "The keys are on the desk. if the door is locked ring the bell",
                "The keys are on the desk. If the door is locked ring the bell."
            ),
            (
                "QA signed off an hour ago. if the error budget drops overnight roll back with the runbook",
                "QA signed off an hour ago. If the error budget drops overnight roll back with the runbook."
            ),
        ])
    func keepsStopBeforeConditionalWithImperative(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "keeps the recogniser's stop before a long conditional clause whose main clause the tags miss",
        arguments: [
            (
                "It signed off an hour ago. if the error budget drops below ninety percent overnight "
                    + "roll back with the runbook in the wiki",
                "It signed off an hour ago. If the error budget drops below 90% overnight "
                    + "roll back with the runbook in the wiki."
            ),
            (
                "The docs are at docs dot example dot com slash start. "
                    + "if you get stuck write to dev dash help at example dot com",
                "The docs are at docs.example.com/start. If you get stuck write to dev-help@example.com."
            ),
        ])
    func keepsStopBeforeLongConditional(input: String, expected: String) {
        let standard = CleaningPipeline.standard(for: .standard(for: .plain), situation: .unknown)
        #expect(standard.run(Draft(text: input)).text == expected)
    }

    @Test(
        "a cut inside a conditional clause after a stop leaves the sentence running on",
        arguments: [
            "the patch is out. if the error budget drops below 90%", "at noon. if the hall is booked",
        ])
    func cutInsideConditionalRunsOn(piece: String) {
        #expect(SentenceBoundaryEvidence.sentenceRunsOn(piece, into: "overnight roll back with the runbook"))
    }

    @Test(
        "keeps a stop before a lowercase word when the preceding words can end a sentence",
        arguments: [
            ("We shipped it. eBay is next", "We shipped it. eBay is next."),
            ("Please send it today. i will check tomorrow", "Please send it today. I will check tomorrow."),
            ("The patient is stable. vitals are normal", "The patient is stable. Vitals are normal."),
            ("the server. crashed twice last night", "The server. Crashed twice last night."),
            ("The price is five dollars. that is cheap", "The price is 5 dollars. That is cheap."),
            ("He is here. she is not", "He is here. She is not."),
            ("Yes. no. maybe", "Yes. No. Maybe."),
        ]
    )
    func keepsCompleteSentencesBeforeLowercaseWords(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "preserves full stops that belong to abbreviations before lowercase words",
        arguments: [
            ("Meet me at 9 a.m. sharp.", "Meet me at 9 am sharp."),
            ("Call me at 5 p.m. tomorrow.", "Call me at 5 pm tomorrow."),
            ("Use tools, e.g. a hammer.", "Use tools, e.g. a hammer."),
            ("That is, i.e. the main one.", "That is, i.e. the main one."),
            ("Apples vs. oranges is a fair fight.", "Apples vs. oranges is a fair fight."),
        ]
    )
    func keepsAbbreviationStops(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test(
        "keeps stops after complete phrasal verbs",
        arguments: [
            ("Let us move on. The meeting is over", "Let us move on. The meeting is over."),
            ("Hold on. The page is loading", "Hold on. The page is loading."),
            ("Please sign up. The form is short", "Please sign up. The form is short."),
            ("We gave up. The team left", "We gave up. The team left."),
            ("Come in. The door is open", "Come in. The door is open."),
            ("Log in. The dashboard opens", "Log in. The dashboard opens."),
            ("Take a look. The report is ready", "Take a look. The report is ready."),
            ("Have a quick look. The report is ready", "Have a quick look. The report is ready."),
        ])
    func keepsPhrasalVerbStops(input: String, expected: String) {
        #expect(cleaned(input) == expected)
    }

    @Test("keeps a pronoun I and a known name capitalized when a false stop is removed")
    func keepsNameAndPronounCase() {
        #expect(
            cleaned("We finished the report. I sent it to Maria")
                == "We finished the report. I sent it to Maria.")
        #expect(cleaned("I sent it to. Paris yesterday") == "I sent it to Paris yesterday.")
        #expect(cleaned("We need the. Monday version") == "We need the Monday version.")
    }

    @Test("a long dictation of stopped sentences is finished as a message inside the rules budget")
    func longStoppedDictation() {
        let text = String(
            repeating: "we finished the report. and sent it today. my manager wants the slides by noon. ",
            count: 200)
        let message = CleaningPipeline.message(for: .standard(for: .document), situation: .unknown)
        // The work is the CPU time of this thread, which other processes on a loaded machine do not add to.
        let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let finished = message.run(Draft(text: text)).text
        let spent = Duration.nanoseconds(Int64(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start))
        #expect(spent < StageTimeout.rules)
        #expect(finished.split(whereSeparator: \.isWhitespace).count == 3_000)
        #expect(finished.hasPrefix("We finished the report and sent it today. My manager wants the slides"))
    }
}
