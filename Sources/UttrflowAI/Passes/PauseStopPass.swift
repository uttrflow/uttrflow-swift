import UttrflowCore

/// Ends a sentence at a sentence-length pause where the words on both sides are clauses of their own, and sets off a head such as "sorry" with a comma. See `Docs/cleanup.md`.
struct PauseStopPass: PieceCleaningPass {
    static let id: PassID = .pauseStop
    static let laws: Set<PassLaw> = Set(PassLaw.allCases)
    static let orderIndependentWith: Set<PassID> = [.spelledInitialism]

    /// Where the text goes; only prose takes a mark at a pause.
    let destination: Destination

    /// The silence long enough to end a sentence for the person speaking.
    let sentencePause: Duration

    init(destination: Destination = .plain, pauses: PauseLength = .usual) {
        self.destination = destination
        self.sentencePause = .seconds(pauses.sentencePause)
    }

    func apply(_ draft: Draft) -> Draft {
        guard Self.prose.contains(destination) else { return draft }
        var draft = draft
        let live = draft.presentIndices
        let unmarked = Self.unmarkedPlaces(in: live, of: draft)
        for position in live.indices.dropLast() {
            let index = live[position]
            let next = live[position + 1]
            guard let pause = draft.pause(before: next), pause >= Self.commaPause,
                !draft.words[index].isLayoutMark, !draft.words[next].isLayoutMark,
                draft.shape(at: index).suffix.isEmpty, !draft.shape(at: index).core.isEmpty
            else { continue }
            // A clause head the speaker set apart is a comma, whatever the length of the pause.
            if Self.heads.contains(draft.shape(at: index).core.lowercased()) {
                if !Self.carryOn.contains(draft.shape(at: next).core.lowercased()) {
                    draft.replace(at: index, with: draft.words[index].text + ",", by: Self.id)
                }
                continue
            }
            // The pause only says where to look: the words on both sides decide.
            guard pause >= sentencePause else { continue }
            let following = phrase(startingAt: position + 1, in: live, of: draft)
            // The words since the last pause are read too, so one place left open does not hide the next.
            let previous = [
                sentence(endingAt: position, in: live, of: draft),
                lastPhrase(endingAt: position, in: live, of: draft),
            ]
            guard
                previous.contains(where: { ClauseEvidence.sentenceEnds(after: $0, before: following) })
                    || unmarked.contains(position)
                        && ClauseEvidence.thoughtEnds(after: previous[0], before: following)
            else { continue }
            draft.replace(at: index, with: WordShape.finished(draft.words[index].text), by: Self.id)
        }
        return draft
    }

    /// The places inside a run of words too long to be one sentence, where the recogniser wrote no stops and the pauses carry more of the evidence.
    private static func unmarkedPlaces(in live: [Int], of draft: Draft) -> Set<Int> {
        var places: Set<Int> = []
        var start = 0
        for position in live.indices {
            let ends =
                draft.words[live[position]].isLayoutMark || draft.shape(at: live[position]).endsSentence
            guard ends || position == live.count - 1 else { continue }
            if position - start >= longestSentence { places.formUnion(start...position) }
            start = position + 1
        }
        return places
    }

    /// More words than the recogniser writes in one sentence. See `Docs/cleanup.md`.
    static let longestSentence = 30

    /// The words from the last sentence end or layout mark through `position`.
    private func sentence(endingAt position: Int, in live: [Int], of draft: Draft) -> [String] {
        let start = live[..<position].lastIndex {
            draft.words[$0].isLayoutMark || draft.shape(at: $0).endsSentence
        }
        return live[(start.map { $0 + 1 } ?? 0)...position].map { draft.words[$0].text }
    }

    /// The words from the last sentence-length pause, sentence end or layout mark through `position`.
    private func lastPhrase(endingAt position: Int, in live: [Int], of draft: Draft) -> [String] {
        let sentence = sentence(endingAt: position, in: live, of: draft)
        let first = position - sentence.count + 1
        let paused = (first...position).last { place in
            place > first && (draft.pause(before: live[place]) ?? .zero) >= sentencePause
        }
        return Array(sentence.suffix(position - (paused ?? first) + 1))
    }

    /// The words from `position` to the next sentence-length pause, sentence end or layout mark; a pause before three words is a thought within them.
    private func phrase(startingAt position: Int, in live: [Int], of draft: Draft) -> [String] {
        var words: [String] = []
        for place in live[position...].indices {
            let word = draft.words[live[place]]
            if word.isLayoutMark { break }
            if words.count >= ClauseEvidence.shortestOpening, let pause = draft.pause(before: live[place]),
                pause >= sentencePause
            {
                break
            }
            words.append(word.text)
            if draft.shape(at: live[place]).endsSentence { break }
        }
        return words
    }

    /// The silence that makes a clause head a pause rather than a breath: the pause that also ends a spoken tag.
    static let commaPause: Duration = .milliseconds(300)

    /// Words that head a clause of their own, so a pause after one is a comma: "sorry, was busy".
    private static let heads: Set<String> = ["sorry", "thanks", "done"]

    /// Words that take a head into its phrase, so no pause between them is a comma: "thanks for", "done with".
    private static let carryOn = FunctionWords.headCarryOns

    private static let prose: Set<Destination> = [.document, .messaging, .email, .plain]
}
