public import UttrflowCore

/// Sets off a clause head such as "sorry" with a comma where the speaker paused after it; a pause never writes a full stop. See `Docs/cleanup.md`.
public struct PauseCommaPass: PieceCleaningPass {
    public static let id: PassID = .pauseComma
    public static let laws: Set<PassLaw> = Set(PassLaw.allCases)
    public static let orderIndependentWith: Set<PassID> = [.spelledInitialism]

    /// Where the text goes; only prose takes a comma from a pause.
    public let destination: Destination

    public init(destination: Destination = .plain) { self.destination = destination }

    public func apply(_ draft: Draft) -> Draft {
        guard Self.prose.contains(destination) else { return draft }
        var draft = draft
        let live = draft.presentIndices
        for (index, next) in zip(live, live.dropFirst()) {
            guard let pause = draft.pause(before: next), pause >= Self.commaPause,
                !draft.words[index].isLayoutMark, !draft.words[next].isLayoutMark,
                draft.shape(at: index).suffix.isEmpty,
                Self.heads.contains(draft.shape(at: index).core.lowercased()),
                !Self.carryOn.contains(draft.shape(at: next).core.lowercased())
            else { continue }
            draft.replace(at: index, with: draft.words[index].text + ",", by: Self.id)
        }
        return draft
    }

    /// The silence that makes a clause head a pause rather than a breath: the pause that also ends a spoken tag.
    static let commaPause: Duration = .milliseconds(300)

    /// Words that head a clause of their own, so a pause after one is a comma: "sorry, was busy".
    private static let heads: Set<String> = ["sorry", "thanks", "done"]

    /// Words that take a head into its phrase, so no pause between them is a comma: "thanks for", "done with".
    private static let carryOn = FunctionWords.headCarryOns

    private static let prose: Set<Destination> = [.document, .messaging, .email, .plain]
}
