// A loaded recogniser's decode as a TranscriptionBackend, so CappedDecodeRetry can call it knowing nothing of the recogniser.
import UttrflowCore

/// Forwards every form of `transcribe` to one decode, naming whatever it throws as a recognition failure.
struct DecodeBackend: TranscriptionBackend {
    /// Decodes samples with a language hint, a vocabulary and the text before the caret.
    let decode: @Sendable ([Float], LanguageCode?, [String], String?) async throws -> RawTranscript

    /// Already loaded, so there is nothing to do.
    func load() async throws(SpeechEngineError) {}

    func transcribe(
        _ samples: [Float], languageHint: LanguageCode?
    ) async throws(SpeechEngineError) -> RawTranscript {
        try await transcribe(samples, languageHint: languageHint, biasedTowards: [])
    }

    func transcribe(
        _ samples: [Float], languageHint: LanguageCode?, biasedTowards vocabulary: [String]
    ) async throws(SpeechEngineError) -> RawTranscript {
        try await transcribe(samples, languageHint: languageHint, biasedTowards: vocabulary, after: nil)
    }

    func transcribe(
        _ samples: [Float], languageHint: LanguageCode?, biasedTowards vocabulary: [String],
        after precedingText: String?
    ) async throws(SpeechEngineError) -> RawTranscript {
        do {
            return try await decode(samples, languageHint, vocabulary, precedingText)
        } catch {
            throw .recognition(failedWith: error)
        }
    }
}
