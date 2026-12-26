public import UttrflowCore

/// Cleans a transcript with any ``CleanupModel`` and refuses a rewrite that changes what the speaker meant.
public struct GenerativeTextTransformer: TextTransformationEngine {
    /// Which engine this stands for.
    public let kind: TransformerKind

    /// The longest allowance this transformer may use; individual requests scale down with their word count.
    public var budget: Duration { .seconds(15) }

    /// The model that rewrites.
    private let model: any CleanupModel
    private let prompts: PromptBuilder
    private let meaningGuard: MeaningPreservationGuard
    /// Which passes the user has left on; where they run is the request's to say, not this value's.
    private let steps: CleaningSteps
    private let doubtful: DoubtfulWords
    /// How fast this model has recently answered, which sizes the next request's allowance.
    private let throughput: ModelThroughput
    /// The policy the last request was answered under where the place repairs grammar.
    private let lastGrammar = LastGrammar()
    /// What an answer's time is measured against; injected so a test need not wait out a slow model.
    private let clock: any Clock<Duration>

    /// The passes run before the model are built per request, so the destination's own policies reach them.
    public init(
        kind: TransformerKind,
        model: any CleanupModel,
        prompts: PromptBuilder = .standard,
        meaningGuard: MeaningPreservationGuard = MeaningPreservationGuard(),
        steps: CleaningSteps = .default,
        doubtful: DoubtfulWords = .standard,
        throughput: ModelThroughput = ModelThroughput(),
        clock: any Clock<Duration> = ContinuousClock()
    ) {
        self.kind = kind
        self.model = model
        self.prompts = prompts
        self.meaningGuard = meaningGuard
        self.steps = steps
        self.doubtful = doubtful
        self.throughput = throughput
        self.clock = clock
    }

    /// Passes the model's own verdict on the spoken language straight through.
    public func availability(for request: TransformationRequest) async -> TransformerAvailability {
        await model.availability(for: request.effectiveLanguage)
    }

    /// Hands the model the instructions for where the words are going, plain text's when that is not known.
    public func warm(for situation: Situation?) async {
        // The words are not heard yet: where the place repairs, the last request's policy is the best guess.
        let formatter = situation.map(DestinationFormatter.standard(for:)) ?? .standard(for: .plain)
        let grammar = formatter.grammar == .repair ? lastGrammar.policy ?? .repair : .asSpoken
        await model.warm(
            instructions: prompts.instructions(for: situation?.destination ?? .plain, grammar: grammar))
    }

    /// Reserves the warm slot for the last piece after earlier model requests have consumed theirs.
    public func reserveFinalPiece(_ situation: Situation?) async {
        await warm(for: situation)
    }

    /// Gives short requests a short turn, a longer one on a Mac measured answering slowly, and never the full engine allowance.
    public func budget(for request: TransformationRequest) -> Duration {
        FoundationModelRequestBudget.allowance(
            for: Self.wordCount(request), timePerWord: throughput.timePerWord)
    }

    /// The words a request's allowance and its measured pace are both counted in.
    private static func wordCount(_ request: TransformationRequest) -> Int {
        WordTokens.tokens(request.transcription.text, .display).count
    }

    /// Rewrites, unwraps and tidies, then throws `outputRejected` when the meaning guard refuses.
    public func transform(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> TransformationResult {
        let prepared = await prepare(request)
        let draft = prepared.draft
        let rewritten = try await timedAnswer(request, prepared)

        // Models echo the shape of the worked examples, so the answer is unwrapped before it is judged.
        let unwrapped = ResponseUnwrapper.unwrap(rewritten, spoken: draft.text)
        // An unchanged answer did no work only when the destination still owes the text formatting.
        if Self.isUnchangedAnswer(unwrapped, spoken: draft.text, formatter: prepared.formatter) {
            throw .outputRejected(
                reason: "the model returned the input unchanged", kind: .unchangedAnswer)
        }
        let (finishing, polished, verdict) = rescued(unwrapped, for: request, prepared)
        let finished = polished.text

        // A refusal is not a failure: the router moves on, and the floor beneath it cannot invent anything.
        if case .rejected(let reason, let kind) = scriptVerdict(on: finished, prepared) {
            throw .outputRejected(reason: reason, kind: kind)
        }
        if case .rejected(let reason, let kind) = verdict {
            throw .outputRejected(reason: reason, kind: kind)
        }

        // Only a taught reading has an entry to count; the screen's and the vocabulary's have none.
        let taken = meaningGuard.readingsTaken(draft: draft, rewritten: finished, offering: prepared.readings)
        // The guard judges words, so a mark added where the clause runs on is taken out here, alone.
        let marked = AddedMarkCheck.checked(finished, against: draft.text).text
        // The guard sees words, not structure, so code that does not hold together is refused here.
        if case .malformed(let reason) = AdapterValidator.verdict(on: marked, in: request.situation) {
            throw .outputRejected(reason: reason, kind: .malformedNotation)
        }
        return TransformationResult(
            text: marked, producedBy: kind,
            cleaning: Self.record(
                before: draft, after: polished, ran: prepared.pipeline.ids + finishing.ids,
                modelAnswer: rewritten),
            entriesTaken: taken.compactMap(\.entryID))
    }

    /// The model's answer to `request`, finished as `transform` finishes it, with the script check's verdict and every meaning check's on it.
    public func explainGuard(
        _ request: TransformationRequest
    ) async throws(TransformationError) -> (answer: String, finished: String, checks: [GuardCheckResult]) {
        let prepared = await prepare(request)
        let answer = try await answer(request, prepared)
        let unwrapped = ResponseUnwrapper.unwrap(answer, spoken: prepared.draft.text)
        let polished = rescued(unwrapped, for: request, prepared).polished
        let script = GuardCheckResult(name: "script", verdict: scriptVerdict(on: polished.text, prepared))
        return (
            answer, polished.text,
            [script] + meaningGuard.checkResults(on: guardInput(polished, prepared, for: request))
        )
    }

    /// The answer finished, with a sentence whose correction the guard refuses offered again as spoken.
    private func rescued(
        _ unwrapped: String, for request: TransformationRequest, _ prepared: ModelDraft
    ) -> (finishing: CleaningPipeline, polished: Draft, verdict: GuardVerdict) {
        let first = finish(unwrapped, for: request, prepared)
        let verdict = meaningGuard.verdict(on: guardInput(first.polished, prepared, for: request))
        guard prepared.grammar == .repair, !verdict.isAccepted,
            let reverted = SentenceReversion.reverting(unwrapped, to: prepared.draft.text)
        else { return (first.finishing, first.polished, verdict) }
        let second = finish(reverted, for: request, prepared)
        return (
            second.finishing, second.polished,
            meaningGuard.verdict(on: guardInput(second.polished, prepared, for: request))
        )
    }

    /// What the passes before the model made of one request, under the steps and readings this engine was built with.
    private func prepare(_ request: TransformationRequest) async -> ModelDraft {
        await ModelDraft(request, steps: steps, doubtful: doubtful)
    }

    /// The model's answer, with how long it took counted towards the next request's allowance.
    private func timedAnswer(
        _ request: TransformationRequest, _ prepared: ModelDraft
    ) async throws(TransformationError) -> String {
        let (rewritten, elapsed) = try await Self.timed(on: clock) { () async throws(TransformationError) in
            try await answer(request, prepared)
        }
        throughput.record(words: Self.wordCount(request), elapsed: elapsed)
        return rewritten
    }

    /// `work`'s result and how long it took on `clock`.
    private static func timed<C: Clock<Duration>>(
        on clock: C, _ work: () async throws(TransformationError) -> String
    ) async throws(TransformationError) -> (String, Duration) {
        let started = clock.now
        let value = try await work()
        return (value, started.duration(to: clock.now))
    }

    /// The model's raw answer to the prepared draft.
    private func answer(
        _ request: TransformationRequest, _ prepared: ModelDraft
    ) async throws(TransformationError) -> String {
        if prepared.formatter.grammar == .repair { lastGrammar.policy = prepared.grammar }
        return try await model.rewrite(
            prompts.userPrompt(
                for: request, spoken: prepared.draft.text, doubtful: prepared.readings,
                preserving: steps.switchedOff),
            prompt: prompts.conversation(
                for: request.situation.destination, grammar: prepared.grammar),
            kind: kind
        )
    }

    /// The unwrapped answer through the passes after the model, with the pipeline that ran.
    private func finish(
        _ unwrapped: String, for request: TransformationRequest, _ prepared: ModelDraft
    ) -> (finishing: CleaningPipeline, polished: Draft) {
        let spoken = prepared.draft.text
        let finishing =
            request.scope.waitsForMessage
            ? CleaningPipeline.afterModelPiece(
                digits: request.situation.digits(for: prepared.formatter), situation: request.situation,
                heard: request.transcription.text, spoken: spoken)
            : CleaningPipeline.afterModel(
                for: prepared.formatter, situation: request.situation, heard: request.transcription.text,
                spoken: spoken, steps: steps, vocabulary: request.vocabulary)
        return (finishing, finishing.run(Draft(keepingLineBreaks: TextTidy.collapseSpacing(unwrapped))))
    }

    /// The script guard's verdict on the finished answer.
    private func scriptVerdict(on finished: String, _ prepared: ModelDraft) -> GuardVerdict {
        meaningGuard.scriptVerdict(
            draft: prepared.draft.text, rewritten: finished, examples: prompts.allWorkedExamples)
    }

    /// What the meaning guard reads of the finished answer, under the destination's layout, grammar and grants.
    private func guardInput(
        _ polished: Draft, _ prepared: ModelDraft, for request: TransformationRequest
    ) -> GuardInput {
        GuardInput(
            draft: prepared.draft, rewritten: polished.text, doubtful: prepared.readings,
            echoed: Self.echo(in: polished), layout: prepared.formatter.layout,
            grammar: prepared.grammar, grants: prepared.pipeline.grants,
            before: request.precedingPiece ?? "")
    }

    /// One account of the passes on both sides of the model, a step that ran on both sides counted once.
    private static func record(
        before: Draft, after: Draft, ran: [PassID], modelAnswer: String
    ) -> CleaningRecord {
        CleaningRecord.merging([
            CleaningRecord(draft: before, ran: ran),
            CleaningRecord(draft: after, ran: ran, modelAnswers: [modelAnswer]),
        ])
    }

    /// The caret's echo the finishing pipeline took back, which the model did answer with and the guard must see.
    private static func echo(in draft: Draft) -> String {
        draft.words.filter { $0.state == .removed(by: CaretEchoPass.id) }.map(\.text)
            .joined(separator: " ")
    }

    /// Whether the model's answer is what the speaker said while the destination still owes it formatting.
    private static func isUnchangedAnswer(
        _ rewritten: String, spoken: String, formatter: DestinationFormatter
    ) -> Bool {
        let spokenCollapsed = TextTidy.collapseSpacing(spoken)
        guard TextTidy.collapseSpacing(rewritten) == spokenCollapsed else { return false }
        // A short reply is accepted as it stands; a fragment is too little to judge.
        guard WordTokens.tokens(spokenCollapsed, .display).count > 3 else { return false }
        return formatter.owesFormatting(spokenCollapsed)
    }
}

/// What the passes before the model made of one request, which its answer is finished and judged against.
struct ModelDraft {
    let formatter: DestinationFormatter
    let pipeline: CleaningPipeline
    /// The draft after the passes, so fillers and self-corrections are gone before the model can rewrite them.
    let draft: Draft
    let readings: [DoubtfulSpan]
    /// Whether this request's grammar is corrected or kept as spoken.
    let grammar: GrammarPolicy

    /// Runs the passes before the model, under the destination's own policies, and reads the doubtful runs.
    init(_ request: TransformationRequest, steps: CleaningSteps, doubtful: DoubtfulWords) async {
        formatter = DestinationFormatter.standard(for: request.situation)
        pipeline = CleaningPipeline.beforeModel(
            for: formatter, situation: request.situation, steps: steps,
            pauses: request.profile.pauses, writesNotation: request.scope.writesNotation)
        draft = pipeline.run(Draft(transcription: request.transcription))
        grammar = .resolved(for: request, draft: draft, formatter: formatter)
        // The sources answer in milliseconds and run beside each other, so the readings cost the call nothing.
        readings = await doubtful.spans(in: draft, for: request.situation)
    }
}
