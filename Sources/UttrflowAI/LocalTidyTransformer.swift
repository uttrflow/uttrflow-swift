public import UttrflowCore

/// The open-weight model with the measured corrections around it: sound-alikes are settled first, and the rules answer where the model does harm. See `Docs/cleanup.md`.
public struct LocalTidyTransformer: TextTransformationEngine {
    /// Always `.localModel`; a result the rules wrote says so itself.
    public var kind: TransformerKind { model.kind }

    private let model: GenerativeTextTransformer
    private let rules: RuleBasedTransformer
    private let repair: SoundAlikeRepair?

    /// Wraps `model`; with no `tuning` measured for it, the model answers alone.
    init(
        model: GenerativeTextTransformer, rules: RuleBasedTransformer, tuning: TidyTuning?,
        sources: [any CandidateSource]
    ) {
        self.model = model
        self.rules = rules
        repair = tuning.map { SoundAlikeRepair(tuning: $0, sources: sources) }
    }

    public func availability(for request: TransformationRequest) async -> TransformerAvailability {
        await model.availability(for: request)
    }

    public func warm(for situation: Situation?) async { await model.warm(for: situation) }

    public var budget: Duration { model.budget }

    public func budget(for request: TransformationRequest) -> Duration { model.budget(for: request) }

    /// Settles sound-alikes, then takes the model's answer except where the rules' is kept.
    public func transform(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> TransformationResult {
        guard let repair else { return try await model.transform(request) }
        let repaired = await repair.repaired(request)
        let result = try await tidied(repaired.request, wasRepaired: !repaired.rewrites.isEmpty)
        guard !repaired.rewrites.isEmpty else { return result }
        let swaps = CleaningRecord(changes: [.init(step: .soundAlikes, replaced: repaired.rewrites)])
        return result.recording(CleaningRecord.merging([swaps, result.cleaning].compactMap(\.self)))
    }

    /// The model's answer in the rules' capitals, or the rules' own answer where the model may not write or lost something.
    private func tidied(
        _ request: TransformationRequest, wasRepaired: Bool
    ) async throws(TransformationError) -> TransformationResult {
        guard !Self.isLeftToTheRules(request) else { return try await rules.transform(request) }
        let answer: TransformationResult
        do {
            answer = try await model.transform(request)
        } catch .outputRejected(let reason, let refusal) where wasRepaired {
            // The next engine is handed the words as heard, so a refusal here keeps the repair by answering itself.
            let ruled = try await rules.transform(request)
            let refused = CleaningRecord.Refusal(engine: kind.rawValue, reason: reason, kind: refusal)
            return ruled.recording((ruled.cleaning ?? CleaningRecord(changes: [])).refused([refused]))
        }
        let ruled = try await rules.transform(request)
        guard !Self.lostASaidMark(answer.text, against: ruled.text) else { return ruled }
        return TransformationResult(
            text: RuledCapitals.applied(to: answer.text, from: ruled.text), producedBy: answer.producedBy,
            cleaning: answer.cleaning, entriesTaken: answer.entriesTaken, changeLedger: answer.changeLedger)
    }

    /// Whether the rules answer alone: in code, in a one-line field, and for Devanagari, where the model's answers scored below theirs.
    static func isLeftToTheRules(_ request: TransformationRequest) -> Bool {
        CaretJoin.codeDestinations.contains(request.situation.destination)
            || DestinationFormatter.standard(for: request.situation).layout.contains(.singleLine)
            || Romaniser.containsDevanagari(request.transcription.text)
    }

    /// Whether the answer holds fewer quotation marks, or fewer of the "and"s said, than the rules wrote.
    static func lostASaidMark(_ answer: String, against ruled: String) -> Bool {
        func quotes(_ text: String) -> Int { text.count { "\"\u{201C}\u{201D}".contains($0) } }
        func joiners(_ text: String) -> Int {
            WordTokens.words(text.lowercased(), .letters).count { $0 == "and" }
        }
        return quotes(ruled) > quotes(answer) || joiners(ruled) > joiners(answer)
    }
}
