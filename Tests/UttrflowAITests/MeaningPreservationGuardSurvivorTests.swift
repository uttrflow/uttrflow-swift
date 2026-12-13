import Testing

@testable import UttrflowAI
@testable import UttrflowCore

/// Verdicts that fail when one comparison in the guard is flipped, for the checks no other test pins down.
@Suite("MeaningPreservationGuard survivors")
struct MeaningPreservationGuardSurvivorTests {
    private let sut = MeaningPreservationGuard()

    /// Words heard at the given scores, in order.
    private func scored(_ words: [(String, Double)]) -> Draft {
        Draft(words: words.map { Draft.Word($0.0, evidence: .score($0.1)) })
    }

    /// A removed word is not in the text, so counting it shifts every later word onto its neighbour's score.
    @Test("reads a kept word's score as its own after a filler before it was taken out")
    func confidenceSkipsRemovedWords() {
        let draft = FillersPass().apply(
            scored([("um", 0.95), ("i", 0.95), ("can", 0.3), ("hear", 0.95), ("you", 0.95)]))

        #expect(draft.text == "i can hear you")
        #expect(
            sut.verdict(draft: draft, rewritten: "I can here you.")
                == .rejected(
                    reason: "the rewrite replaced high-confidence 'hear' with a sound-alike", kind: .lostWord)
        )
    }

    /// The guard's one caller filters to function words first, so only the count itself can show the filter.
    @Test("counts only function words as churn, however many content words the runs hold")
    func churnCountsFunctionWordsOnly() {
        let churn = { (kept: String, rewritten: String) in
            MeaningPreservationGuard.functionWordChurn(
                MeaningPreservationGuard.grammarTokens(kept),
                MeaningPreservationGuard.grammarTokens(rewritten))
        }

        #expect(churn("the report sat on the desk", "the letter sat on the table") == 0)
        #expect(churn("the report sat on the desk", "a report sat in the desk") == 4)
    }

    /// Three words may grow to twice their count plus four, and not one word more.
    @Test("refuses growth one word past twice what was said plus four, and allows it at the limit")
    func growthLimitIsExact() {
        let said = "send the report"
        let atLimit = "Please send the report to the board before Friday afternoon."
        let pastLimit = "Please send the report to the board before Friday afternoon today."

        #expect(MeaningPreservationGuard.lengthVerdict(original: said, rewritten: atLimit) == .accepted)
        #expect(
            MeaningPreservationGuard.lengthVerdict(original: said, rewritten: pastLimit)
                == .rejected(reason: "the rewrite is far longer than what was said", kind: .tooLong))
    }

    /// Three words are short enough to keep one; at four the retention floor applies.
    @Test("skips the retention floor at three words and applies it from four")
    func retentionFloorStartsAfterThreeWords() {
        #expect(
            MeaningPreservationGuard.lengthVerdict(original: "yes I will", rewritten: "Yes.") == .accepted)
        #expect(
            MeaningPreservationGuard.lengthVerdict(original: "yes I will go", rewritten: "Yes.")
                == .rejected(reason: "the rewrite dropped most of what was said", kind: .tooShort))
    }

    /// A mark the recogniser wrote inside a kept word answers only for that mark, never for a spoken one after it.
    @Test("counts a spoken comma after a hyphenated word as written")
    func inheritedMarksCountOnlyTheirOwnMark() {
        let draft = SpokenPunctuationPass().apply(Draft(text: "it is well-known comma right"))

        #expect(draft.text == "it is well-known, right")
        #expect(
            MeaningPreservationGuard.spokenPunctuationVerdict(
                draft: draft, rewritten: "It is well-known, right.")
                == .accepted)
    }

    /// Only a content word or a negation a pass took out without its grant must come back; a small word need not.
    @Test("asks back only content words and negations among unauthorised removals")
    func restoredKeepsContentAndNegationsOnly() {
        let restored = { (text: String) in
            MeaningPreservationGuard.restored([UnauthorisedRemoval(pass: .stammers, text: text)]).map(
                \.token.text)
        }

        #expect(restored("the") == [])
        #expect(restored("report") == ["report"])
        #expect(restored("not") == ["not"])
    }

    /// A one-letter reading is written only as a whole word, never as the first letter of a longer one.
    @Test("finds a one-letter reading only where it stands as a word")
    func oneLetterReadingIsAWholeWord() {
        #expect(!MeaningPreservationGuard.isWritten("a", in: "apple pie"))
        #expect(MeaningPreservationGuard.isWritten("a", in: "a pie"))
    }

    /// Unpunctuated dictation counts one sentence per forty words, rounded up.
    @Test("allows one sentence of churn per forty unpunctuated words, rounding up")
    func churnSentencesRoundUpPerFortyWords() {
        let sentences = { (count: Int) in
            let text = Array(repeating: "word", count: count).joined(separator: " ")
            return MeaningPreservationGuard.churnSentences(RewriteAlignment(kept: text, rewritten: text))
        }

        #expect(sentences(40) == 1)
        #expect(sentences(41) == 2)
    }

    /// Each line holding words counts them from nothing, one per word.
    @Test("counts the words on each line, one per word")
    func wordsPerLineCountsEachWordOnce() {
        #expect(MeaningPreservationGuard.wordsPerLine("one two\nthree") == [2, 1])
    }

    @Test("cuts a run of capitals before the capital that opens a lower-case word, never before a plural's s")
    func identifierPartsAfterCapitals() {
        #expect(MeaningPreservationGuard.identifierParts("OAuth") == ["o", "auth"])
        #expect(MeaningPreservationGuard.identifierParts("XMLParser") == ["xml", "parser"])
        #expect(MeaningPreservationGuard.identifierParts("URLs") == ["urls"])
        #expect(MeaningPreservationGuard.identifierParts("macOS") == ["mac", "os"])
    }

    @Test(
        "keeps letters joined to a word, a joined initialism written apart, and a percent written as its mark"
    )
    func spokenTokensWrittenAsOne() {
        let accepts = { (kept: String, written: String) in
            sut.verdict(draft: Draft(text: kept), rewritten: written).isAccepted
        }
        #expect(accepts("use o auth two for the browser", "Use OAuth 2 for the browser."))
        #expect(accepts("a service account for CICD jobs", "A service account for CI/CD jobs."))
        #expect(
            accepts("log dot info (\"user percent s logged in\", ip)", "log.info(\"user %s logged in\", ip)"))
        #expect(!accepts("use o auth two for the browser", "Use Auth 2 for the browser."))
        #expect(!accepts("a service account for CICD jobs", "A service account for CD jobs."))
    }

    /// A handle, tag or path cannot hold a space, so it closes up the words said for it; prose keeps them apart.
    @Test("words closed up into a handle, tag or path survive, and no other join does")
    func wordsClosedUpIntoNotation() {
        let accepts = { (draft: String, rewritten: String) in
            MeaningPreservationGuard().verdict(draft: Draft(text: draft), rewritten: rewritten) == .accepted
        }
        #expect(
            accepts(
                "the bakery on corner street opens. tag us at corner bakes so we can share",
                "The bakery on Corner Street opens. Tag us @cornerbakes so we can share."))
        #expect(accepts("sign up at example.org/clean up", "Sign up at example.org/cleanup."))
        #expect(!accepts("we walk there every day", "We walk there everyday."))
        #expect(!accepts("tag us at corner bakes", "Tag us @cornerbikes."))
        #expect(!accepts("tag us at corner bakes today", "Tag us @bakes today."))
        #expect(!accepts("tag corner bakes", "Tag @cornerbakes corner bakes."))
        #expect(!accepts("tag corner bakes", "Tag @cornerbakes cornerbakes."))
        #expect(!accepts("please tag corner bakes this afternoon", "@cornerbakes please tag this afternoon."))
    }

    /// A notation stands for the words it closes up once, uses them up, and only where they were said.
    @Test("a notation uses up the words it closes up, once, in their place")
    func notationUsesUpItsWordsInPlace() {
        let invented = { (draft: String, rewritten: String) in
            MeaningPreservationGuard.inventionVerdict(
                RewriteAlignment(kept: draft, rewritten: rewritten), echo: [], under: InventionAllowance())
                != .accepted
        }
        #expect(!invented("tag corner bakes", "Tag @cornerbakes."))
        #expect(invented("tag corner bakes", "Tag @cornerbakes corner bakes."))
        #expect(invented("tag corner bakes", "Tag @cornerbakes cornerbakes."))
        let kept = MeaningPreservationGuard.grammarTokens("please tag corner bakes this afternoon")
        #expect(
            MeaningPreservationGuard.closedUpIntoNotation(kept, in: "@cornerbakes please tag this afternoon.")
                .kept
                .isEmpty)
        #expect(
            MeaningPreservationGuard.closedUpIntoNotation(kept, in: "Please tag @cornerbakes this afternoon.")
                .kept
                == [2, 3])
    }
}
