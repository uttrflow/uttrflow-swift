import Foundation
import Synchronization
import Testing
import UttrflowCore

@testable import UttrflowSpeech

@Suite("A loaded recogniser's decode, called as a backend")
struct DecodeBackendTests {
    private struct Handed: Equatable {
        let samples: [Float]
        let hint: LanguageCode?
        let vocabulary: [String]
        let precedingText: String?
    }

    private struct Broken: Error {}

    @Test("every form of transcribe reaches the one decode with all it was given")
    func forwardsEveryForm() async throws {
        let handed = Mutex<[Handed]>([])
        let backend = DecodeBackend { samples, hint, vocabulary, precedingText in
            handed.withLock {
                $0.append(
                    Handed(samples: samples, hint: hint, vocabulary: vocabulary, precedingText: precedingText)
                )
            }
            return RawTranscript(text: "heard")
        }

        try await backend.load()
        #expect(try await backend.transcribe([1], languageHint: .english).text == "heard")
        _ = try await backend.transcribe([2], languageHint: nil, biasedTowards: ["kettle"])
        _ = try await backend.transcribe([3], languageHint: nil, biasedTowards: ["kettle"], after: "Put the")

        #expect(backend.minimumDuration == .zero)
        #expect(
            handed.withLock { $0 } == [
                Handed(samples: [1], hint: .english, vocabulary: [], precedingText: nil),
                Handed(samples: [2], hint: nil, vocabulary: ["kettle"], precedingText: nil),
                Handed(samples: [3], hint: nil, vocabulary: ["kettle"], precedingText: "Put the"),
            ])
    }

    @Test("a decode that throws is a failed transcription, and a refused language stays a refusal")
    func namesFailures() async {
        let broken = DecodeBackend { _, _, _, _ in throw Broken() }
        let refusal = SpeechEngineError.unsupportedLanguage(.english)
        let refusing = DecodeBackend { _, _, _, _ in throw refusal }

        await #expect(
            throws: SpeechEngineError.transcriptionFailed(description: Broken().localizedDescription)
        ) {
            try await broken.transcribe([1], languageHint: nil)
        }
        await #expect(throws: refusal) { try await refusing.transcribe([1], languageHint: nil) }
    }
}
