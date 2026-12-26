// Tidies a whole dictation as one text: joined, split by its words where it is long, laid out and finished. See `Docs/cleanup-design.md` §7.
import UttrflowAI
import UttrflowCore

extension DictationPipeline {
    /// The windows of one dictation tidied as one text, finished as a message and expanded; nil when nothing is writable.
    func join(
        _ windows: [HeardWindow], going situation: Situation, seeing appContext: AppContext,
        vocabulary: [String], recording metrics: any MetricsRecording,
        correcting corrector: (any WordCorrecting)? = nil, for mine: Int
    ) async -> JoinedDictation? {
        let formatter = DestinationFormatter.standard(for: situation)
        let joined = PieceJoiner.whole(windows, under: formatter, going: situation)
        let heard = await correctAcrossSeams(
            joined, seeing: appContext, recording: metrics, correcting: corrector, for: mine)
        let parts = await tidyParts(
            of: heard, seeing: appContext, recording: metrics, for: mine)
        let laid = laidOut(parts, of: heard, under: formatter, going: situation)
        let whole = await finishMessage(
            laid, going: situation, seeing: appContext, vocabulary: vocabulary, for: mine)
        // Dictation writes Latin letters only, including snippet expansions. See `Docs/latin-output.md`.
        let enforcement = LatinScript.enforcement(of: whole.cleaned.text)
        let written = PreferredSpelling.applied(
            to: RomanisedVariants.canonicalised(enforcement.text), preferring: await spellings())
        guard written.hasRecognisableContent else { return nil }
        let expanded = await expand(
            written, laidOut: formatter.layout, in: appContext.bundleIdentifier, recording: metrics,
            for: mine)
        return JoinedDictation(
            parts: parts, laid: laid, whole: whole, formatter: formatter, expanded: expanded,
            scriptConversions: ScriptConversions(enforcement))
    }

    /// Gives the dictionary the whole transcript, keeping only proposals that cross a joint between windows.
    private func correctAcrossSeams(
        _ whole: HeardWhole, seeing appContext: AppContext, recording metrics: any MetricsRecording,
        correcting corrector: (any WordCorrecting)?, for mine: Int
    ) async -> HeardWhole {
        guard !whole.joints.isEmpty else { return whole }
        let seams = PieceSeams(
            boundaries: whole.joints.map(\.word), changed: whole.corrected.corrections.map(\.wordRange))
        let proposed = await correct(
            whole.heard, seeing: appContext, recording: metrics, acrossSeams: seams, correcting: corrector,
            for: mine
        ).corrections
        // An applied correction carries the marks of its words, which applying it again would double.
        return whole.correcting(proposed.filter { seams.admits($0.wordRange) })
    }

    /// Tidies each part of the text in order, each after the words of the one before it; a refused part alone falls back.
    private func tidyParts(
        of whole: HeardWhole, seeing appContext: AppContext, recording metrics: any MetricsRecording,
        for mine: Int
    ) async -> [Piece] {
        let requests = partRequests(of: whole.spoken, seeing: appContext, cut: TextParts.ranges)
        if isStillRunning(mine) { heldWork.dropAnswers(except: requests) }
        var tidied: [Piece] = []
        // A cancelled dictation inserts nothing, so the parts after it are not asked for.
        for (index, request) in requests.enumerated() where !wasCancelled(mine) {
            let part = request.transcription
            let cleaned = await tidy(
                request, finalPiece: index == requests.count - 1, recording: metrics, for: mine)
            tidied.append(Piece(heard: part, corrected: .unchanged(part.text), cleaned: cleaned))
        }
        if isStillRunning(mine) { heldWork.cancel() }
        return tidied
    }

    /// What the tidier is asked for each part of the text, while the key is held and after it alike.
    func partRequests(
        of spoken: Transcription, seeing appContext: AppContext, cut: ([String]) -> [Range<Int>]
    ) -> [TransformationRequest] {
        // Every part of a dictation is tidied against the one screen read, so all see one situation.
        let (situation, profile) = tidyingFrame(seeing: appContext)
        // Notation is judged and written on the whole: a part that opens inside a query or formula reads as prose.
        let scope: CleaningScope =
            NotationEvidence.writesNotation(in: spoken.text, situation: situation) ? .notated : .piece
        let parts =
            scope == .notated ? [spoken] : spoken.parts(cut(WordTokens.words(spoken.text, .display)))
        return parts.enumerated().map { index, part in
            TransformationRequest(
                transcription: part, context: appContext, profile: profile, situation: situation,
                scope: scope, precedingPiece: index == 0 ? nil : parts[index - 1].text)
        }
    }

    /// The tidied parts as one text, laid out where the speaker paused; a pause places a list or a paragraph, never a stop.
    private func laidOut(
        _ parts: [Piece], of whole: HeardWhole, under formatter: DestinationFormatter,
        going situation: Situation
    ) -> Piece {
        let places = PausedPlaces(
            in: whole.spoken, joints: whole.spokenJoints,
            atLeast: .seconds(runningProfile.pauses.sentencePause))
        var paused: [PausedText] = []
        var start = 0
        for part in parts {
            let words = WordTokens.words(part.heard.text, .display)
            let range = start..<(start + words.count)
            // Raw words are inserted as heard, so nothing is laid out over them.
            paused +=
                part.cleaned.producedBy == .untidied
                ? [PausedText(text: part.cleaned.text, pause: .zero)]
                : places.cut(
                    // A stop inside a sentence goes first, or the pause behind it would part a paragraph there.
                    CleaningPipeline.sentenceBoundaries.run(Draft(keepingLineBreaks: part.cleaned.text)).text,
                    saying: words, from: range.lowerBound)
            start = range.upperBound
        }
        let text =
            paused.count > 1
            ? PieceJoiner.laidOut(
                paused.map(\.text), under: formatter,
                steps: situation.cleaningSteps(runningCleaner.cleaningSteps), pauses: paused.map(\.pause))
            : paused.first?.text ?? ""
        let kinds = Set(parts.map(\.cleaned.producedBy))
        return Piece(
            heard: whole.heard, corrected: whole.corrected,
            cleaned: TransformationResult(
                // Any part the model left to the rules makes the whole a rules result.
                text: text, producedBy: kinds.count == 1 ? parts[0].cleaned.producedBy : .rules,
                cleaning: parts.count == 1 ? parts[0].cleaned.cleaning : nil,
                entriesTaken: parts.flatMap(\.cleaned.entriesTaken)))
    }
}

/// What the windows of one dictation became, before anything is inserted.
struct JoinedDictation: Sendable {
    /// The parts of the text as each was tidied; one for all but a long dictation.
    let parts: [Piece]
    /// The parts as one text, laid out where the speaker paused, before the message's own passes.
    let laid: Piece
    /// The text finished as one message.
    let whole: Piece
    let formatter: DestinationFormatter
    let expanded: ExpandedTranscript
    /// What script enforcement converted before the snippets expanded.
    let scriptConversions: ScriptConversions
}
