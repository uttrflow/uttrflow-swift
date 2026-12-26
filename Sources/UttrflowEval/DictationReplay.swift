// One recording dictated through the real pipeline, from key-down to the text the app would insert.
import UttrflowAudio
package import UttrflowCore
import UttrflowDictionary
import UttrflowPipeline

/// Plays recordings into a fresh `DictationPipeline` each, with an empty dictionary and nothing on screen.
package struct DictationReplay: Sendable {
    /// How a dictation ended.
    package enum Ending: Sendable, Equatable {
        case inserted(String)
        /// Nothing was inserted, and the message a person would have seen.
        case nothing(String)

        /// The text in the field afterwards.
        package var text: String {
            switch self {
            case .inserted(let text): text
            case .nothing: ""
            }
        }
    }

    private let speech: any SpeechEngine
    private let cleaner: any TranscriptCleaning

    package init(speech: any SpeechEngine, cleaner: any TranscriptCleaning) {
        self.speech = speech
        self.cleaner = cleaner
    }

    package func dictate(_ audio: AudioSamples) async -> Ending {
        // What is worked on while a key is held matches the work after release, so a file handed over at once reads as if spoken live.
        let playback = PlaybackCaptureEngine(audio: audio, realTime: false)
        let pipeline = DictationPipeline(
            capture: playback, speech: speech, cleaner: cleaner, context: FixedScreen(),
            inserter: UnseenInserter(), corrector: Self.emptyDictionary)
        let states = await pipeline.states()
        let watcher = Task { () -> DictationState in
            for await state in states where !state.isBusy && state != .idle { return state }
            return .idle
        }
        await pipeline.startRecording()
        await pipeline.finishRecording()
        return Self.ending(await watcher.value)
    }

    static func ending(_ state: DictationState) -> Ending {
        switch state {
        case .inserted(let outcome): .inserted(outcome.text)
        case .failed(let failure): .nothing(failure.message)
        case .idle, .recording, .transcribing, .tidying, .inserting, .executed, .discarded:
            .nothing("the dictation ended as \(state)")
        }
    }

    /// The corrector as the app runs it for somebody who has added no word yet.
    static let emptyDictionary: any WordCorrecting = {
        let index = PhoneticIndex(entries: [])
        return DictionaryCorrections { _ in index }
    }()
}
