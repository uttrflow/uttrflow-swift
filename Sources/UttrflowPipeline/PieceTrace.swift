// The stage-by-stage account of a dictation recognised in pieces and tidied as one text, as `uttrflow-dev explain --pieces` prints it.
import UttrflowAI
import UttrflowCore

/// What each stage did to one dictation's words. See `Docs/dictation-trace.md`.
public struct PieceTrace: Sendable {
    /// Each recognised piece through the dictionary, before the pieces were joined.
    let pieces: [HeardWindow]
    /// What tidying them as one text made of them; nil when nothing writable was left.
    let joined: JoinedDictation?
    /// The text the dictation would insert, or nil when it would refuse it as silence.
    public let text: String?

    /// The account, one labelled line per fact: each piece as heard, each part as tidied, then the whole.
    public var lines: [String] {
        pieces.enumerated().flatMap { index, piece in Self.rows(of: piece, numbered: index + 1) }
            + wholeRows
            + [DictationExplanation.row("result", text.map(DictationExplanation.shown) ?? "nothing writable")]
    }

    private static func rows(of piece: HeardWindow, numbered number: Int) -> [String] {
        let corrected =
            piece.corrected.text == piece.heard.text
            ? [] : [DictationExplanation.row("dictionary", piece.corrected.text)]
        return [DictationExplanation.row("piece \(number)", piece.heard.text)] + corrected
    }

    /// The stages that read the whole text; a part's own words are named only where there are several.
    private var wholeRows: [String] {
        guard let joined else { return [] }
        let spoken =
            pieces.count == 1 ? [] : [DictationExplanation.row("whole", joined.laid.corrected.text)]
        let parts = joined.parts.enumerated().flatMap { index, part in
            (joined.parts.count == 1
                ? [] : [DictationExplanation.row("part \(index + 1)", part.heard.text)])
                + DictationExplanation.cleaningRows(of: part.cleaned)
                + [
                    DictationExplanation.row("tidied by", part.cleaned.producedBy.rawValue),
                    DictationExplanation.row("tidied", DictationExplanation.shown(part.cleaned.text)),
                ]
        }
        return spoken + parts
            + [
                DictationExplanation.row("laid out", DictationExplanation.shown(joined.laid.cleaned.text)),
                DictationExplanation.row("message", DictationExplanation.shown(joined.whole.cleaned.text)),
            ]
    }
}
