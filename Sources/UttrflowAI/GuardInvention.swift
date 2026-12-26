// The guard's invention check: a word the rewrite wrote with no origin in what was said.
import UttrflowCore

/// What a rewrite may write that the words heard do not hold.
struct InventionAllowance {
    var doubtful: [DoubtfulSpan] = []
    var excused: Set<Int> = []
    var romanisedHindi: Bool?
    var formRepairs = false
}

extension MeaningPreservationGuard {
    /// Refuses a content word the model brought in, an addition being the same fault as a loss read the other way.
    static func inventionVerdict(
        kept: [GrammarToken], rewritten: [GrammarToken], echo: [GrammarToken],
        allowing doubtful: [DoubtfulSpan]
    ) -> GuardVerdict {
        inventionVerdict(
            RewriteAlignment(
                kept: kept.map(\.text).joined(separator: " "),
                rewritten: rewritten.map(\.text).joined(separator: " ")),
            echo: echo, under: InventionAllowance(doubtful: doubtful))
    }

    /// Refuses a content or meaning-bearing word with no origin in the same aligned run or an offered reading for it.
    static func inventionVerdict(
        _ alignment: RewriteAlignment, echo: [GrammarToken], under allowance: InventionAllowance
    ) -> GuardVerdict {
        // A draft the checks cannot read romanises into words with no counterpart here, so the base checks keep it.
        guard alignment.kept.allSatisfy(\.isPlain) else { return .accepted }
        let romanisedHindiContext =
            allowance.romanisedHindi
            ?? hasRomanisedHindiContext(alignment.kept + alignment.rewritten + echo)
        let origins = (alignment.kept + echo).filter(\.isPlain)
        let originIndex = WordOccurrenceIndex(origins)
        // A handle, tag or path closing up words said apart uses them up and stands for them once.
        let closedUp = closedUpIntoNotation(alignment.kept, in: alignment.rewrittenText)
        var usedOrigins = closedUp.kept
        var notations = closedUp.written
        // Each offered run's chosen reading and the words of it written so far: "I scream" covers two.
        var usedReadings: [Int: (candidate: String, parts: Set<Int>)] = [:]
        for index in alignment.rewritten.indices
        where alignment.rewritten[index].isPlain && !allowance.excused.contains(index)
            && (isContent(alignment.rewritten[index])
                || FunctionWords.isMeaningBearing(alignment.rewritten[index].lookup))
        {
            let token = alignment.rewritten[index]
            if let notation = notations.firstIndex(of: DoubtfulSpan.closedUp(token.matching)) {
                notations.remove(at: notation)
                continue
            }
            if let origins = originIndex.matchingOrigins(
                token, allowingRomanisedHindiSpellings: romanisedHindiContext,
                allowingFormRepairs: allowance.formRepairs, excluding: usedOrigins)
            {
                usedOrigins.formUnion(origins)
                continue
            }
            // An item number laid out where the speaker said its ordinal: "first book the hall" as "1. Book the hall".
            if let ordinal = origins.indices.first(where: { origin in
                !usedOrigins.contains(origin)
                    && NumberFormsPass.ordinalUnits[origins[origin].matching].map(String.init)
                        == token.matching
            }), let place = Int(token.matching),
                opensListItem(place, bulleted: false, in: alignment.rewrittenText)
            {
                usedOrigins.insert(ordinal)
                continue
            }
            let reading = offeredReading(
                at: index, in: alignment, from: allowance.doubtful, chosen: usedReadings)
            if let reading {
                usedReadings[reading.span, default: (reading.candidate, [])].parts.insert(reading.part)
            } else {
                return .rejected(reason: "the rewrite invented '\(token.text)'", kind: .inventedWord)
            }
        }
        return .accepted
    }

    /// The offered reading whose unused word this rewritten token writes, over a run the recogniser doubted.
    private static func offeredReading(
        at index: Int, in alignment: RewriteAlignment, from doubtful: [DoubtfulSpan],
        chosen: [Int: (candidate: String, parts: Set<Int>)]
    ) -> (span: Int, candidate: String, part: Int)? {
        let token = alignment.rewritten[index]
        for (spanIndex, span) in doubtful.enumerated() {
            let used = chosen[spanIndex]
            let overlaps = alignment.keptRuns(spelled: DoubtfulSpan.closedUp(span.heard)).enumerated()
                .filter { span.isDoubted(at: $0.offset) }.map(\.element).contains { source in
                    alignment.changes.contains { change in
                        change.kept.overlaps(source) && change.rewritten.contains(index)
                    }
                }
            guard overlaps else { continue }
            // Once a run's reading is chosen, its later words come from that same reading.
            let candidates = span.candidates.map(\.spelling).filter { candidate in
                used.map { $0.candidate == candidate } ?? true
            }
            for candidate in candidates {
                if let part = unusedPart(of: candidate, writing: token, besides: used?.parts ?? []) {
                    return (spanIndex, candidate, part)
                }
            }
        }
        return nil
    }

    /// The place of the offered spelling's word this token writes, each word answering once, never a substring.
    private static func unusedPart(
        of candidate: String, writing token: GrammarToken, besides used: Set<Int>
    ) -> Int? {
        let parts = grammarTokens(candidate)
        return parts.indices.first { !used.contains($0) && survives(parts[$0].matching, as: token) }
    }
}
