// One recording dictated through the real pipeline, from key-down to the text the app would insert.
import UttrflowAudio
package import UttrflowCore
import UttrflowDictionary
import UttrflowPipeline

/// Plays recordings into a fresh `DictationPipeline` each, with an empty dictionary and nothing on screen.
package struct DictationReplay: Sendable {
    /// How a recording reaches the pipeline.
    package enum Pace: Sendable {
        /// At speaking pace, so the pieces are cut where a live dictation cuts them.
        case spoken
        /// Whole at key-down, which saves the time it took to say and may cut elsewhere.
        case atOnce
    }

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
    private let pace: Pace

    package init(speech: any SpeechEngine, cleaner: any TranscriptCleaning, pace: Pace = .spoken) {
        self.speech = speech
        self.cleaner = cleaner
        self.pace = pace
    }

    package func dictate(_ audio: AudioSamples) async -> Ending {
        let playback = PlaybackCaptureEngine(audio: audio, sharesEarly: true, realTime: pace == .spoken)
        let pipeline = DictationPipeline(
            capture: playback, speech: speech, cleaner: cleaner, context: FixedScreen(),
            inserter: UnseenInserter(), corrector: Self.emptyDictionary)
        let states = await pipeline.states()
        let watcher = Task { () -> DictationState in
            for await state in states where !state.isBusy && state != .idle { return state }
            return .idle
        }
        await pipeline.startRecording()
        await playback.playedOut()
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
