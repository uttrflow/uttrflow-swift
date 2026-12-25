import UttrflowCore

// The guard's checks as one ordered list, so a new check is a row and the order is data.
/// What every guard check reads: the draft, the rewrite and the policy, with the costly derivations made once and only when a check asks.
final class GuardInput {
    let draft: Draft
    /// The text the rewrite is measured against; the draft's own text unless a caller judged a bare string.
    let original: String
    let rewritten: String
    let doubtful: [DoubtfulSpan]
    let echoed: String
    let layout: LayoutPolicy
    let grammar: GrammarPolicy
    let grants: [PassID: RemovalGrant]
    /// What the speaker said before this draft in the same dictation, which may back a word but is never judged.
    let before: String
    let excusingPreamble: Bool

    init(
        draft: Draft, rewritten: String, doubtful: [DoubtfulSpan] = [], echoed: String = "",
        layout: LayoutPolicy = [.paragraphs, .lists], grammar: GrammarPolicy = .repair,
        grants: [PassID: RemovalGrant] = CleaningPipeline.standard.grants, before: String = ""
    ) {
        self.draft = draft
        original = draft.text
        self.rewritten = MeaningPreservationGuard.respellingClockTimes(rewritten, as: draft.text)
        self.doubtful = doubtful
        self.echoed = echoed
        self.layout = layout
        self.grammar = grammar
        self.grants = grants
        self.before = before
        excusingPreamble = MeaningPreservationGuard.rewriteStartsWithOfferedReading(
            draft: draft, rewritten: self.rewritten, offering: doubtful)
    }

    /// An input for the text checks alone, which read only the two strings.
    init(text: String, rewritten: String, excusingPreamble: Bool) {
        draft = Draft(text: text)
        original = text
        self.rewritten = rewritten
        doubtful = []
        echoed = ""
        layout = [.paragraphs, .lists]
        grammar = .repair
        grants = [:]
        before = ""
        self.excusingPreamble = excusingPreamble
    }

    lazy var restored = MeaningPreservationGuard.restored(
        RemovalAudit.unauthorised(in: draft, grants: grants))
    /// What a rewrite may write back as the speaker's: the words a pass overreached on, with the rest of the run it took them in.
    lazy var restorable = MeaningPreservationGuard.grammarTokens(
        RemovalAudit.restorable(in: draft, grants: grants).joined(separator: " ")
    ).filter(\.isPlain)
    lazy var alignment = RewriteAlignment(kept: original, rewritten: rewritten)
    lazy var readings = MeaningPreservationGuard.readingVerdict(doubtful, in: alignment)
    /// The words an offered reading or the dictation's own topic accounts for, which the word checks leave to that evidence.
    lazy var excused = readings.excused.union(
        MeaningPreservationGuard.contextBacked(draft, aligned: alignment, before: before))
    /// Whether the rewrite writes the kept words in their order, so only marks, case and layout changed.
    lazy var sameWords = MeaningPreservationGuard.sameWords(original, rewritten)
}

/// One named check of a rewrite.
struct GuardCheck: Sendable {
    /// What a check asks of a rewrite whose words are the kept words in their order, marks and case aside.
    enum SameWords: Sendable {
        /// The whole check, because marks, case or layout alone can break it.
        case judged
        /// Nothing, because the check reads only which words stand where.
        case proven
        /// Only the part of the check that reads case or marks.
        case narrowed(@Sendable (GuardInput) -> GuardVerdict)
    }

    let name: String
    /// Whether a rewrite opening with the reading offered for the first doubtful run is excused from this check.
    let excusedByOfferedReading: Bool
    let sameWords: SameWords
    let judge: @Sendable (GuardInput) -> GuardVerdict

    init(
        _ name: String, excusedByOfferedReading: Bool = false, sameWords: SameWords = .judged,
        judge: @escaping @Sendable (GuardInput) -> GuardVerdict
    ) {
        self.name = name
        self.excusedByOfferedReading = excusedByOfferedReading
        self.sameWords = sameWords
        self.judge = judge
    }

    /// This check's verdict, skipped where an offered reading excuses it and cut down to what the words cannot prove.
    func verdict(on input: GuardInput) -> GuardVerdict {
        if excusedByOfferedReading && input.excusingPreamble { return .accepted }
        switch sameWords {
        case .judged: return judge(input)
        case .proven: return input.sameWords ? .accepted : judge(input)
        case .narrowed(let narrower): return input.sameWords ? narrower(input) : judge(input)
        }
    }
}

extension MeaningPreservationGuard {
    /// The checks on the text's overall shape, in the order the first refusal is taken.
    static let textChecks: [GuardCheck] = [
        GuardCheck("empty") { emptyVerdict(original: $0.original, rewritten: $0.rewritten) },
        GuardCheck("preamble", excusedByOfferedReading: true) {
            preambleVerdict(original: $0.original, rewritten: $0.rewritten)
        },
        GuardCheck("length", sameWords: .proven) {
            lengthVerdict(original: $0.original, rewritten: $0.rewritten)
        },
        GuardCheck("numbers") { numberVerdict(original: $0.original, rewritten: $0.rewritten) },
        GuardCheck("symbols") { symbolVerdict(original: $0.original, rewritten: $0.rewritten) },
    ]

    /// Every check of a rewrite, in the order the first refusal is taken.
    static let checks: [GuardCheck] =
        textChecks + [
            GuardCheck("spokenPunctuation") {
                spokenPunctuationVerdict(draft: $0.draft, rewritten: $0.rewritten)
            },
            GuardCheck("scriptWordCount") {
                scriptWordCountVerdict(original: $0.original, rewritten: $0.rewritten)
            },
            GuardCheck("scriptWordOrder") {
                scriptWordOrderVerdict(original: $0.original, rewritten: $0.rewritten)
            },
            GuardCheck("removal") {
                removalVerdict($0.restored, kept: $0.original, rewritten: $0.rewritten, echoed: $0.echoed)
            },
            GuardCheck("readings", sameWords: .proven) { $0.readings.verdict },
            GuardCheck("confidentHomophone", sameWords: .proven) {
                confidentHomophoneVerdict($0.draft, aligned: $0.alignment, excusing: $0.excused)
            },
            GuardCheck("layout") {
                layoutVerdict(kept: $0.original, rewritten: $0.rewritten, layout: $0.layout)
            },
            GuardCheck(
                "grammar",
                sameWords: .narrowed {
                    sameWordsGrammarVerdict($0.alignment, styled: styledCapitals(in: $0.draft))
                }
            ) {
                grammarVerdict(
                    $0.alignment, excusing: $0.excused, echoed: $0.echoed, allowing: $0.doubtful,
                    restoring: $0.restorable, policy: $0.grammar,
                    styled: MeaningPreservationGuard.styledCapitals(in: $0.draft))
            },
        ]

    /// The first refusal among the checks, in order.
    static func verdict(of checks: [GuardCheck], on input: GuardInput) -> GuardVerdict {
        for check in checks {
            let verdict = check.verdict(on: input)
            if !verdict.isAccepted { return verdict }
        }
        return .accepted
    }

    /// The first refusal among every check, in order.
    func verdict(on input: GuardInput) -> GuardVerdict {
        Self.verdict(of: Self.checks, on: input)
    }

    /// Every check's verdict by name, for diagnosis rather than the first refusal alone.
    func checkResults(on input: GuardInput) -> [GuardCheckResult] {
        Self.checks.map { GuardCheckResult(name: $0.name, verdict: $0.verdict(on: input)) }
    }
}

/// One named check's verdict on a rewrite.
public struct GuardCheckResult: Sendable, Equatable {
    /// The check's name in the ordered list.
    public let name: String
    /// What the check alone made of the rewrite.
    public let verdict: GuardVerdict
}
