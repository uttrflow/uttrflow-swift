import UttrflowAI
import UttrflowCore

/// One stretch of a dictation's words, as heard, as corrected and as tidied.
struct Piece: Sendable {
    let heard: Transcription
    let corrected: CorrectedTranscript
    let cleaned: TransformationResult
}
