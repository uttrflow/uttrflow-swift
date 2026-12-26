public import UttrflowCore

extension CleaningPipeline {
    /// Every pass in the shipped order, for plain text at a caret that says nothing.
    public static let standard = standard(for: .standard(for: .plain), situation: .unknown)

    /// The piece's passes and the spelled letters joined, so a model is handed "API" rather than "a p i".
    public static func beforeModel(
        for formatter: DestinationFormatter, situation: Situation, steps: CleaningSteps = .default,
        pauses: PauseLength = .usual, writesNotation: Bool = true
    ) -> CleaningPipeline {
        let steps = situation.cleaningSteps(steps)
        return CleaningPipeline(
            passes: piece(
                numbers: formatter.numbers, digits: situation.digits(for: formatter),
                layout: formatter.layout,
                insertionPoint: situation.insertion, destination: formatter.destination,
                intent: situation.intent, steps: steps, pauses: pauses, mode: situation.adapterMode,
                writesNotation: writesNotation, namesFrom: situation
            ).passes + initialisms(steps: steps))
    }

    /// Every pass the user has left on over a whole message, in the shipped order: the piece's, then the message's.
    public static func standard(
        for formatter: DestinationFormatter, situation: Situation, steps: CleaningSteps = .default,
        vocabulary: [String] = [], pauses: PauseLength = .usual
    ) -> CleaningPipeline {
        CleaningPipeline(
            passes: piece(
                numbers: formatter.numbers, digits: situation.digits(for: formatter),
                insertionPoint: situation.insertion,
                destination: formatter.destination, intent: situation.intent, steps: steps,
                pauses: pauses, screen: situation, mode: situation.adapterMode
            ).passes
                + message(for: formatter, situation: situation, steps: steps, vocabulary: vocabulary).passes)
    }

    /// The passes right on any piece; `screen` binds doubted runs, `namesFrom` (else `screen`) sets the naming convention, and a piece of a dictation not yet whole is `writesNotation: false`.
    public static func piece(
        numbers: NumberPolicy, digits: DigitGrouping, layout: LayoutPolicy = [.paragraphs, .lists],
        insertionPoint: InsertionPoint = .unknown, destination: Destination = .plain,
        intent: WritingIntent = .unknown, steps: CleaningSteps = .default, pauses: PauseLength = .usual,
        screen: Situation = .unknown, mode: AdapterMode = .auto, readsWholeText: Bool = true,
        writesNotation: Bool = true, namesFrom: Situation? = nil
    ) -> CleaningPipeline {
        let steps = screen.cleaningSteps(steps)
        let identifiers = ScreenVocabulary(screen)
        let naming = NamingConvention.infer(
            from: namesFrom.map(ScreenVocabulary.init) ?? identifiers, language: intent.language)
        // Prose writes an amount with its dollar sign; code, SQL, a cell and a terminal keep the word.
        let numberPass: any PieceCleaningPass =
            [.document, .email, .messaging, .plain].contains(destination)
            ? AmountFormsPass(policy: numbers, digits: digits)
            : NumberFormsPass(policy: numbers, digits: digits)
        var cleanings: [any PieceCleaningPass] = [
            FillersPass(), RepeatedPhrasePass(), StammersPass(), SelfCorrectionPass(),
            // Spoken punctuation must mark a stop before LayoutWordsPass checks for a break after it.
            SpokenPunctuationPass(
                destination: destination, fieldRole: intent.fieldRole, region: intent.region, pauses: pauses,
                mode: mode),
            SpokenEmojiPass(destination: destination),
            LayoutWordsPass(
                layout: layout, insertionPoint: insertionPoint, readsWholeText: readsWholeText),
            SpelledNamePass(destination: destination),
            numberPass,
            ContractionsPass(), SpacingPass(),
            // Last, so a pause inside a number or a removed filler is read on the words left standing.
            PauseStopPass(destination: destination, pauses: pauses),
        ]
        // Only a screen showing an identifier adds the pass, so every other pipeline keeps its list of passes.
        if !identifiers.identifiers.isEmpty,
            let afterCorrection = cleanings.firstIndex(where: { $0.id == .selfCorrection })
        {
            cleanings.insert(ScreenIdentifierPass(vocabulary: identifiers), at: afterCorrection + 1)
        }
        // A piece's layout waits for the message, but the slot its notation is written in is read from the caret.
        let caretText = insertionPoint.precedingText ?? screen.insertion.precedingText
        let markup =
            destination == .codeEditor ? MarkupPosition.at(caretText, language: intent.language) : nil
        // Text between tags and a comment or quoted value are prose to the casing commands, whatever the region says.
        let inCode =
            destination == .codeEditor && intent.region.isCode && markup != .slot(.text) && markup != .quoted
        let notation = NotationEvidence.applicability(
            destination: destination, region: intent.region,
            statement: SQLPosition.at(caretText), markup: markup, mode: mode)
        if let layoutPosition = cleanings.firstIndex(where: { $0.id == .layoutWords }) {
            // Only a Markdown document names its lists and headings by what is already written.
            if CaretStructure.isMarkdown(documentName: screen.app.documentName) {
                cleanings.insert(
                    MarkdownContinuationPass(position: .at(insertionPoint.precedingText)), at: layoutPosition)
            }
            // A spreadsheet cell holding a formula, or empty and opened by "equals", reads references and operators.
            if destination == .spreadsheet, writesNotation, let caretText,
                let cell = FormulaNotationPass.eligibleCell(caretText, mode: mode),
                let punctuation = cleanings.firstIndex(where: { $0.id == .spokenPunctuation })
            {
                cleanings.insert(
                    FormulaNotationPass(
                        cellHoldsFormula: cell.hasPrefix("="), cellIsEmpty: cell.isEmpty,
                        caretInString: caretText.filter { $0 == "\"" }.count % 2 == 1,
                        argumentSeparator: FormulaNotationPass.systemSeparator),
                    at: punctuation)
            }
            if writesNotation, NotationEvidence.mayActivate(notation, in: destination, markup: markup) {
                // Markup reads its colons, semicolons and dashes by slot, before punctuation takes them as marks.
                let punctuation = cleanings.firstIndex { $0.id == .spokenPunctuation }
                cleanings.insert(
                    CodeEditorCommandsPass(
                        destination: destination, language: intent.language, markup: markup,
                        evidence: notation, cutsStammers: steps.runs(.stammers)),
                    at: markup?.slot == nil ? layoutPosition : punctuation ?? layoutPosition)
                // After the spoken layout words, so a spoken "new line" is a break by then.
                if destination == .sqlEditor,
                    let spoken = cleanings.firstIndex(where: { $0.id == .layoutWords })
                {
                    cleanings.insert(
                        SQLLayoutPass(layout: SQLLayout.at(insertionPoint.precedingText)), at: spoken + 1)
                    // After the notation has written its comparisons, which decide whether a quotation is a value.
                    cleanings.insert(
                        SQLQuotingPass(
                            style: SQLQuoting.identifierStyle(in: insertionPoint.precedingText),
                            precedingWord: SQLQuoting.lastWord(of: insertionPoint.precedingText)),
                        at: spoken + 2)
                }
            }
            // A query's date is read once the number pass has written it, so one reader serves prose and statements.
            if destination == .sqlEditor, mode != .prose,
                let numbers = cleanings.firstIndex(where: { $0.id == .numberForms })
            {
                cleanings.insert(SQLDateLiteralPass(), at: numbers + 1)
            }
            // A JSON file's code reads its pairs once the numbers are written, so a value's type is known.
            if writesNotation, destination == .codeEditor, intent.language == .json, intent.region == .code,
                mode != .prose, let numbers = cleanings.firstIndex(where: { $0.id == .numberForms })
            {
                cleanings.insert(JSONValuesPass(), at: numbers + 1)
            }
            // A code editor's comments and a code editor set to plain prose take no casing: its rows are identifiers.
            if (destination != .codeEditor || inCode) && !(mode == .prose && destination == .codeEditor) {
                cleanings.insert(
                    SpokenCasingPass(destination: destination, naming: naming),
                    at: cleanings.firstIndex { $0.id == .layoutWords } ?? layoutPosition)
            }
        }
        return CleaningPipeline(piece: cleanings.filter { steps.runs($0.id) })
    }

    /// The passes that finish a model's answer to a whole message: the caret's echo taken back, then the message's.
    public static func afterModel(
        for formatter: DestinationFormatter, situation: Situation, heard: String? = nil,
        spoken: String? = nil, steps: CleaningSteps = .default, vocabulary: [String] = []
    ) -> CleaningPipeline {
        CleaningPipeline(
            passes: afterModelPiece(
                digits: situation.digits(for: formatter), situation: situation, heard: heard, spoken: spoken
            ).passes
                + message(
                    for: formatter, situation: situation, heard: heard, steps: steps, vocabulary: vocabulary
                ).passes)
    }

    /// What finishes a model's answer to one piece before the final message-wide passes run.
    static func afterModelPiece(
        digits: DigitGrouping, situation: Situation, heard: String? = nil, spoken: String? = nil
    ) -> CleaningPipeline {
        CleaningPipeline(piece: [
            SpokenPunctuationPass(
                destination: situation.destination, fieldRole: situation.intent.fieldRole,
                region: situation.intent.region, mode: situation.adapterMode),
            CaretEchoPass(
                state: sentenceState(in: situation), precedingText: situation.insertion.precedingText,
                spokenText: heard),
            CaretCloserPass(precedingText: situation.insertion.precedingText, spokenText: spoken),
            DigitGroupingPass(digits: digits, spokenText: spoken),
        ])
    }

    /// The sentence-boundary check alone, asked before pauses lay a text out as well as with the message's passes.
    package static let sentenceBoundaries = CleaningPipeline(wholeText: [SentenceBoundaryPass()])

    /// The passes asked once of a whole message, spelled letters to the final stop; `heard` is what `.asSpoken` copies.
    public static func message(
        for formatter: DestinationFormatter, situation: Situation, heard: String? = nil,
        steps: CleaningSteps = .default, vocabulary: [String] = []
    ) -> CleaningPipeline {
        let casing = AcronymCasingPass(
            destination: formatter.destination, vocabulary: vocabulary, onScreen: situation.app.textOnScreen)
        // Only a chat takes "at Sam" as a mention; everywhere else it is a word.
        let mentions: [any WholeTextCleaningPass] =
            formatter.destination == .messaging
            ? [AtMentionPass(precedingText: situation.insertion.precedingText)] : []
        // An email body, or a letter in a document, has a greeting and a sign-off to set apart; a subject or recipient field is one line.
        let letterDestination = formatter.destination == .email || formatter.destination == .document
        let structure: [any WholeTextCleaningPass] =
            letterDestination && situation.intent.fieldRole == .message
                && formatter.layout.contains(.paragraphs)
            ? [EmailStructurePass(requiresLetter: formatter.destination == .document)] : []
        // The name slots need no field role: a body whose role is unreported still holds a letter, and a one-line field has no paragraphs.
        let letterNames: [any WholeTextCleaningPass] =
            letterDestination && formatter.layout.contains(.paragraphs)
            ? [
                LetterNamesPass(
                    requiresLetter: formatter.destination == .document, vocabulary: vocabulary, casing: casing
                )
            ] : []
        return CleaningPipeline(
            wholeText: initialisms(steps: steps) + [casing] + mentions + structure + [
                SentenceBoundaryPass(),
                FirstWordPass(
                    policy: formatter.firstWord, state: sentenceState(in: situation),
                    onScreen: situation.app.textOnScreen, heard: heard,
                    capitaliseCalendarWords: formatter.firstWord == .fromInsertionPoint
                        && formatter.destination != .codeEditor,
                    vocabulary: vocabulary, casing: casing, keepsCommandCase: formatter.keepsCommandCase),
            ] + letterNames + [
                CommentMarkerPass(
                    opensComment: formatter.destination == .codeEditor
                        && CaretStructure.opensComment(
                            precedingText: situation.insertion.precedingText,
                            documentName: situation.app.documentName)
                ),
                TerminalStopPass(
                    policy: terminalStop(formatter, in: situation), layout: formatter.layout,
                    insertionPoint: situation.insertion, destination: formatter.destination,
                    region: situation.intent.region),
            ])
    }

    /// The one registration of the spelled-letter join, a whole-text pass filtered like every other step.
    private static func initialisms(steps: CleaningSteps) -> [any WholeTextCleaningPass] {
        [SpelledInitialismPass()].filter { steps.runs($0.id) }
    }

    /// The caret's sentence state, except a query editor's caret inside a statement is mid-sentence: the grammar position outranks the prose position.
    private static func sentenceState(in situation: Situation) -> InsertionPoint.SentenceState {
        guard situation.destination == .sqlEditor,
            SQLPosition.at(situation.insertion.precedingText).isMidStatement
        else {
            return situation.insertion.sentenceState
        }
        return .midSentence
    }

    /// The formatter's stop policy, except a code editor takes `.always` when the caret sits in a comment.
    private static func terminalStop(
        _ formatter: DestinationFormatter, in situation: Situation
    ) -> TerminalStopPolicy {
        guard formatter.destination == .codeEditor else { return formatter.terminalStop }
        return situation.intent.region == .comment ? .always : formatter.terminalStop
    }
}

extension AppContext {
    /// The strings read off the screen a name can be sighted in: title, selection and the text at the caret.
    var textOnScreen: [String] {
        [documentName, selectedText, precedingText, followingText].compactMap { $0 }
    }
}

extension PassID {
    /// A listed name said as letters and number words, written fused.
    static let spelledName: PassID = "spelledName"
}
