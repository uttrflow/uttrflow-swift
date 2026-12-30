public import UttrflowCore

/// Builds the model's instructions and user prompt from three layers: the contract, the destination's block and the situation. See `Docs/cleanup.md`.
public struct PromptBuilder: Sendable, Equatable {
    /// The label the text before a mid-sentence caret sits behind; the contract teaches the model to read it.
    public static let caretLabel = "Text before the caret:"
    /// The label the end of the previous piece of the same dictation sits behind.
    public static let precedingLabel = "Said just before:"
    /// The label the half-heard runs and their readings sit behind.
    public static let doubtfulLabel = "Doubtful words:"
    /// The label the cleanup steps the user switched off sit behind.
    static let preservedLabel =
        "Cleanup steps switched off by the user; preserve these words, even when examples suggest otherwise:"
    /// The most characters of preceding text quoted to the model.
    public static let caretLimit = 120

    /// The shared rules and examples for one grammar policy.
    struct Wording: Sendable, Equatable {
        let contract: String
        let examples: [WorkedExample]

        /// The wording for English prose with correction on.
        static let correcting = Wording(
            contract: PromptContract.correctingText, examples: PromptContract.correctingExamples)
    }

    /// What a repairing request is shown in place of `contract` and `contractExamples`.
    let correcting: Wording

    /// The rules every destination shares.
    public let contract: String
    /// The examples every destination is shown, ahead of its block's own.
    public let contractExamples: [WorkedExample]
    public let blocks: [PromptBlockID: PromptBlock]

    public init(contract: String, contractExamples: [WorkedExample], blocks: [PromptBlockID: PromptBlock]) {
        // A prompt given one wording shows it under either policy.
        self.init(
            contract: contract, contractExamples: contractExamples, blocks: blocks,
            correcting: Wording(contract: contract, examples: contractExamples))
    }

    init(
        contract: String, contractExamples: [WorkedExample], blocks: [PromptBlockID: PromptBlock],
        correcting: Wording
    ) {
        self.correcting = correcting
        self.contract = contract
        self.contractExamples = contractExamples
        self.blocks = blocks
    }

    /// The shipping prompt.
    public static let standard = PromptBuilder(
        contract: PromptContract.text, contractExamples: PromptContract.examples,
        blocks: PromptBlocks.standard, correcting: .correcting)

    // MARK: Instructions

    /// The block the destination's formatter names, falling back to plain text's for an id no block carries.
    public func block(for destination: Destination) -> PromptBlock {
        let id = DestinationFormatter.standard(for: destination).promptBlock
        return blocks[id] ?? blocks["plain"] ?? PromptBlock(id: id, rules: "", examples: [])
    }

    /// The contract, the destination's style rules, then the shared and the destination's examples.
    public func instructions(for destination: Destination, grammar: GrammarPolicy = .asSpoken) -> String {
        conversation(for: destination, grammar: grammar).instructions
    }

    /// The same contract, rules and examples, with the examples kept apart so a chat model can be shown them as turns.
    func conversation(for destination: Destination, grammar: GrammarPolicy = .asSpoken) -> ModelPrompt {
        let block = block(for: destination)
        let wording =
            grammar == .repair ? correcting : Wording(contract: contract, examples: contractExamples)
        return ModelPrompt(
            rules: [wording.contract, block.rules].joined(separator: "\n\n"),
            examples: wording.examples + block.examples)
    }

    /// The conversation one request is answered under, its grammar policy resolved from its words.
    public func conversation(for request: TransformationRequest, spoken: String? = nil) -> ModelPrompt {
        let policy = GrammarPolicy.resolved(
            for: request, draft: Draft(text: spoken ?? request.transcription.text),
            formatter: DestinationFormatter.standard(for: request.situation))
        return conversation(for: request.situation.destination, grammar: policy)
    }

    /// Every sentence the model is shown for a destination, so a test can prove the corpus reuses none of them.
    public func workedExamples(for destination: Destination) -> [String] {
        (everyContractExample + block(for: destination).examples).flatMap(\.sentences)
    }

    /// Every sentence any destination is shown, each once.
    public var allWorkedExamples: [String] {
        var seen: Set<String> = []
        return
            (everyContractExample
            + blocks.values.sorted { $0.id.rawValue < $1.id.rawValue }.flatMap(\.examples))
            .flatMap(\.sentences)
            .filter { seen.insert($0).inserted }
    }

    private var everyContractExample: [WorkedExample] {
        contractExamples + correcting.examples.filter { !contractExamples.contains($0) }
    }

    // MARK: The user prompt

    /// The situation lines above the quoted words, in the same shape as the worked examples.
    public func userPrompt(
        for request: TransformationRequest, spoken: String? = nil, doubtful: [DoubtfulSpan] = [],
        preserving switchedOff: Set<PassID> = []
    ) -> String {
        let spoken =
            "Spoken: \"\(PromptText.markedLines(PromptText.spoken(spoken ?? request.transcription.text)))\""
        let preservedSteps = CleaningSteps.offered.map(\.id).filter(switchedOff.contains)
        let preferences =
            preservedSteps.isEmpty
            ? []
            : [
                "\(Self.preservedLabel) "
                    + preservedSteps.map { CleaningSteps.name(of: $0) }.joined(separator: ", ")
            ]
        let preceding =
            request.scope == .piece
            ? Self.finalSentence(of: request.precedingPiece).map { ["\(Self.precedingLabel) \"\($0)\""] }
                ?? []
            : []
        return
            (situationBlock(for: request.situation, doubtful: doubtful) + preceding + preferences + [spoken])
            .joined(separator: "\n")
    }

    /// The "Typed into:" line, the caret line and the doubtful-words line, each only when there is something to say.
    public func situationBlock(for situation: Situation, doubtful: [DoubtfulSpan] = []) -> [String] {
        var lines: [String] = []
        if let place = AppContextDescriber.describe(situation) { lines.append(place) }
        if let caret = Self.caretText(situation.insertion) { lines.append("\(Self.caretLabel) \"\(caret)\"") }
        if let readings = Self.doubtfulText(doubtful) { lines.append("\(Self.doubtfulLabel) \(readings)") }
        return lines
    }

    /// Each doubtful run, what it was heard at and the readings offered for it, or `nil` when none were.
    static func doubtfulText(_ spans: [DoubtfulSpan]) -> String? {
        guard !spans.isEmpty else { return nil }
        return spans.prefix(DoubtfulWords.maximumSpans)
            .map {
                "\"\(PromptText.quoted($0.heard))\" \(doubtNote($0)) — could be: "
                    + $0.candidates.map { PromptText.quoted($0.spelling) }.joined(separator: ", ")
            }
            .joined(separator: "; ")
    }

    /// The measured score, and for a word heard surely the reason it is doubted all the same.
    static func doubtNote(_ span: DoubtfulSpan) -> String {
        switch span.reason {
        case .lowScore: "(heard at \(hundredths(span.confidence)))"
        case .outOfContext: "(heard at \(hundredths(span.confidence)), unusual in this sentence)"
        case .homophoneClass, .softwareSense:
            "(heard at \(hundredths(span.confidence)), sounds like another word)"
        case .spelledOnScreen: "(heard at \(hundredths(span.confidence)), spelled so on screen)"
        }
    }

    /// A confidence as two decimal places, without a number formatter for one number.
    static func hundredths(_ value: Double) -> String {
        let scaled = Int((min(1, max(0, value)) * 100).rounded())
        return "\(scaled / 100).\(scaled % 100 < 10 ? "0" : "")\(scaled % 100)"
    }

    /// The tail of the text before a mid-sentence caret, secrets dropped and cut at a word boundary, or `nil` anywhere else.
    static func caretText(_ insertion: InsertionPoint, limit: Int = caretLimit) -> String? {
        guard insertion.sentenceState == .midSentence,
            let preceding = insertion.vocabulary.precedingText
        else {
            return nil
        }
        return tail(of: PromptText.quoted(preceding), limit: limit)
    }

    /// The last sentence of the previous piece, cut at a word boundary, or `nil` when it said nothing.
    static func finalSentence(of piece: String?, limit: Int = caretLimit) -> String? {
        guard var body = piece.map({ Substring(PromptText.quoted($0)) }) else { return nil }
        let ends: (Character) -> Bool = { $0.isWhitespace || ".?!".contains($0) }
        while let last = body.last, ends(last) { body.removeLast() }
        let start =
            body.lastIndex(where: { ".?!".contains($0) }).map { body.index(after: $0) } ?? body.startIndex
        let sentence = String(body[start...].drop(while: \.isWhitespace))
        guard !sentence.isEmpty else { return nil }
        return tail(of: sentence, limit: limit)
    }

    /// The text whole when it fits the budget, else its tail from the first word boundary inside it.
    private static func tail(of flattened: String, limit: Int) -> String {
        guard flattened.count > limit else { return flattened }
        let tail = flattened.suffix(limit)
        // A single word longer than the whole budget keeps the hard cut rather than vanishing.
        let kept = tail.firstIndex(of: " ").map { tail[tail.index(after: $0)...] } ?? tail
        return "…\(kept)"
    }
}
