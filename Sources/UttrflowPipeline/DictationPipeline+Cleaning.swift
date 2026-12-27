// The stages after recognition: dictionary, tidier, message passes and snippets.
import UttrflowAI
public import UttrflowCore

extension DictationPipeline {
    /// Puts the user's own spellings in, leaving the transcript alone if it cannot. §19.
    func correct(
        _ transcription: Transcription, seeing appContext: AppContext,
        recording metrics: any MetricsRecording, acrossSeams seams: PieceSeams? = nil,
        correcting chosen: (any WordCorrecting)? = nil, for mine: Int? = nil
    ) async -> CorrectedTranscript {
        // Moving a word needs evidence, candidates, a score and the gate, so any one off leaves the words as heard.
        let correcting: [QualityLayer] = [.evidenceCapture, .candidateGeneration, .scoring, .overrideGate]
        guard correcting.allSatisfy(layers.isOn) else { return .unchanged(transcription.text) }
        let corrector = chosen ?? runningCorrector
        let allowed = localTailLimit(StageTimeout.correction, for: mine)
        do {
            let timed =
                try await metrics.measuringInTime(.correction, clock: clock, generation: mine) {
                    try await withinTail(allowed, for: mine) { [corrector] in
                        if let seams {
                            try await corrector.weighAcrossSeams(transcription, at: seams, seeing: appContext)
                        } else {
                            try await corrector.weigh(transcription, seeing: appContext)
                        }
                    }
                }
            guard let weighed = timed else {
                skipped(.correction, allowed.budgeted ? .budget : .timeout, for: mine)
                return .unchanged(transcription.text)
            }
            // The commonest answer, and not worth rebuilding a string to arrive at itself.
            guard !weighed.corrections.isEmpty else {
                return CorrectedTranscript.unchanged(transcription.text).holding(weighed.held)
            }
            return DictationCorrection.applying(weighed.corrections, to: transcription.text)
                .holding(weighed.held)
        } catch {
            skipped(.correction, .error, for: mine)
            return .unchanged(transcription.text)
        }
    }

    /// The situation and languages a piece is tidied in: the dictation's own, or what this screen implies.
    func tidyingFrame(seeing appContext: AppContext) -> (situation: Situation, profile: UserProfile) {
        (
            dictationContext?.situation
                ?? SituationResolver.resolve(from: appContext, overrides: runningOverrides),
            dictationContext?.profile ?? runningProfile
        )
    }

    /// Everything the pieces and the whole message account for so far, whether or not a page is told.
    func cleaningAccount(including whole: CleaningRecord?) -> CleaningRecord {
        CleaningRecord.merging(cleaningRecords + [whole].compactMap(\.self))
    }

    /// Hands the dictation's account to its page when anything was tidied or skipped; never a secure field.
    func reportCleaning(for delivery: Delivery) async {
        if !cleaningRecords.isEmpty, !destinationIsSecure, delivery != .command {
            var record = CleaningRecord.merging(cleaningRecords)
            record.dictionaryRevision = dictationContext?.corrector.revision
            await cleaningRecorder.record(record)
        }
    }

    /// Keeps a piece's cleaning record for the dictation's account, unless that dictation has ended.
    func keep(_ cleaning: CleaningRecord, for mine: Int) {
        guard isStillRunning(mine) else { return }
        cleaningRecords.append(cleaning)
    }

    /// Tidies one part, falling back to exactly what was said. The only optional stage.
    func tidy(
        _ request: TransformationRequest, finalPiece: Bool, recording metrics: any MetricsRecording,
        for mine: Int
    ) async -> TransformationResult {
        if let early = await earlyAnswer(to: request, recording: metrics, for: mine) { return early }
        let spoken = request.transcription
        // A request made on its own, by a tool, is no part of a release and has no deadline.
        let modelDeadline = isStillRunning(mine) ? modelDeadline : nil
        if finalPiece, modelDeadline?.isSpent != true {
            await runningCleaner.reserveFinalPiece(request.situation)
        }
        // Not `.rules`: no pass ran over these words, and a record that says otherwise cannot be read.
        let untidied = TransformationResult(text: spoken.text, producedBy: .untidied)
        guard layers.isOn(.formatting) else { return untidied }
        guard let allowed = tailLimit(StageTimeout.transformation, for: mine) else {
            skipped(.tidy, .budget, for: mine)
            return untidied
        }

        let coldStart = ColdStartMeter()
        do {
            let tidied = try await metrics.measuringInTime(.transformation, clock: clock, generation: mine) {
                try await ColdStartMeter.$current.withValue(coldStart) {
                    try await withinTail(allowed, for: mine) {
                        [cleaner = runningCleaner] in
                        try await ModelDeadline.$current.withValue(modelDeadline) {
                            try await cleaner.clean(request)
                        }
                    }
                }
            }
            if coldStart.total > .zero { await metrics.recordTidyColdStart(coldStart.total) }
            // A language model that never answers costs the tidying, never the words.
            guard let tidied else {
                skipped(.tidy, allowed.budgeted ? .budget : .timeout, for: mine)
                return untidied
            }
            // A cancelled dictation's record is not merged into the one now under way.
            if let cleaning = tidied.cleaning { keep(cleaning, for: mine) }
            return tidied
        } catch {
            skipped(.tidy, .error, for: mine)
            return untidied
        }
    }

    /// Asks the cleaner for the message's own passes once over the joined text; untidied words stay as they were.
    func finishMessage(
        _ joined: Piece, going situation: Situation, seeing appContext: AppContext, vocabulary: [String],
        for mine: Int? = nil
    ) async -> Piece {
        guard joined.cleaned.producedBy != .untidied else { return joined }
        guard let allowed = tailLimit(StageTimeout.transformation, for: mine) else {
            skipped(.finish, .budget, for: mine)
            return joined
        }
        let request = TransformationRequest(
            transcription: joined.heard.saying(joined.corrected), context: appContext,
            profile: runningProfile,
            situation: situation, vocabulary: vocabulary)
        let cleaner = runningCleaner
        let text = joined.cleaned.text
        // Past the limit the words stay as they were tidied; the message pass only finishes what they already say.
        guard
            let finished = try? await withinTail(
                allowed, for: mine,
                {
                    await cleaner.finishMessage(text, for: request)
                })
        else {
            skipped(.finish, allowed.budgeted ? .budget : .timeout, for: mine)
            return joined
        }
        return Piece(
            heard: joined.heard, corrected: joined.corrected,
            cleaned: TransformationResult(
                text: finished, producedBy: joined.cleaned.producedBy,
                cleaning: joined.cleaned.cleaning, entriesTaken: joined.cleaned.entriesTaken))
    }

    /// Recognised pieces cleaned as one dictation's are, from the dictionary to the snippets; nothing is inserted.
    public func clean(_ heard: [Transcription], seeing appContext: AppContext) async -> CleanedDictation {
        let trace = await trace(heard, seeing: appContext)
        return CleanedDictation(pieces: trace.pieces.map(\.corrected.text), text: trace.text)
    }

    /// What each stage did to recognised pieces cleaned as one dictation's are. See `Docs/dictation-trace.md`.
    public func trace(_ heard: [Transcription], seeing appContext: AppContext) async -> PieceTrace {
        let (situation, _) = tidyingFrame(seeing: appContext)
        // One corrector for the whole dictation, so its pieces share one correction budget.
        let corrector = await runningCorrector.fixed(for: appContext)
        // Ranked from the source a dictation ranks its words from, against this screen.
        let vocabulary = await speechWords(appContext)
        var pieces: [HeardWindow] = []
        var start = Duration.zero
        for piece in heard {
            // A dictation number never under way, so no piece's record joins a real dictation's account.
            let corrected = await correct(
                piece, seeing: appContext, recording: NoOpMetricsRecorder(), correcting: corrector,
                for: generation + 1)
            let end = start + piece.audioDuration
            pieces.append(HeardWindow(heard: piece, corrected: corrected, span: start..<end))
            start = end
        }
        let joined = await join(
            pieces, going: situation, seeing: appContext, vocabulary: vocabulary,
            recording: NoOpMetricsRecorder(), correcting: corrector, for: generation + 1)
        return PieceTrace(
            pieces: pieces, joined: joined,
            text: joined.map { LatinScript.enforced($0.expanded.text) })
    }

    /// What a phrase said on its own reaches the snippet matcher as: the dictionary, then the rules, no model.
    public func arrival(ofSpoken phrase: String) async -> String {
        let heard = Transcription(text: phrase)
        let nowhere = AppContext()
        let corrected = await correct(heard, seeing: nowhere, recording: NoOpMetricsRecorder())
        let spoken = heard.saying(corrected)
        guard let tidied = await tidiedPhrase(spoken, seeing: nowhere) else {
            return LatinScript.enforced(corrected.text)
        }
        let situation = SituationResolver.resolve(from: nowhere, overrides: runningOverrides)
        let message = TransformationRequest(
            transcription: spoken, context: nowhere, profile: runningProfile, situation: situation)
        return LatinScript.enforced(await runningCleaner.finishMessage(tidied, for: message))
    }

    /// A phrase tidied by the rules as a piece, with no model and no casing or closing stop; nil when tidying is off.
    func tidiedPhrase(_ spoken: Transcription, seeing context: AppContext) async -> String? {
        guard layers.isOn(.formatting) else { return nil }
        let situation = SituationResolver.resolve(from: context, overrides: runningOverrides)
        let piece = TransformationRequest(
            transcription: spoken, context: context, profile: runningProfile, situation: situation,
            scope: .piece)
        return try? await RuleBasedTransformer(steps: runningCleaner.cleaningSteps).transform(piece).text
    }

    /// Expands the snippets that fire in `application` under the destination's layout; a blank expansion does nothing.
    func expand(
        _ text: String, laidOut layout: LayoutPolicy, in application: String?,
        recording metrics: any MetricsRecording, for mine: Int
    ) async -> ExpandedTranscript {
        let allowed = localTailLimit(StageTimeout.expansion, for: mine)
        do {
            let timed = try await metrics.measuringInTime(.expansion, clock: clock, generation: mine) {
                try await withinTail(allowed, for: mine) { [snippets] in
                    try await snippets.expand(text, in: application)
                }
            }
            guard let expanded = timed else {
                skipped(.expansion, allowed.budgeted ? .budget : .timeout, for: mine)
                return .unchanged(text)
            }
            guard !expanded.text.isBlank else { return .unchanged(text) }
            // A line break is Return in a single-line field, so an expansion's breaks join as the tidier's did.
            return layout.contains(.singleLine) ? expanded.onOneLine : expanded
        } catch {
            skipped(.expansion, .error, for: mine)
            return .unchanged(text)
        }
    }
}

/// Each piece as heard with the dictionary's spellings in it, and the text a dictation of those pieces would insert.
public struct CleanedDictation: Sendable, Equatable {
    public let pieces: [String]
    /// Nil when nothing writable is left, which a dictation refuses as silence.
    public let text: String?
}
