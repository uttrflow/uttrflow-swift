// Times the passes that run over the whole joined text after key release, against dictation length.
import Foundation
import Testing

@testable import UttrflowAI
@testable import UttrflowCore
@testable import UttrflowPipeline

/// The post-release whole-text chain at 30, 120 and 300 seconds of speech; prints one WHOLETEXT line per length.
@Suite("Whole-text cost against dictation length", .serialized)
struct WholeTextCostProbeTests {
    /// Invented sentences, about twelve words each, the size of one five-second piece at 150 words a minute.
    private static let sentences = [
        "so the plan for next week is to finish the import screen first",
        "then we check the numbers with the team on tuesday after lunch",
        "the a p i returns the list in pages of fifty items each time",
        "we should also write down what happens when the network drops out",
        "after that the settings page needs one more pass for the labels",
        "remind me to send the draft to the reviewers before friday evening",
    ]

    /// Windows for `seconds` of speech, one per five seconds.
    private static func windows(seconds: Int) -> [HeardWindow] {
        (0..<(seconds / 5)).map { index in
            let text = sentences[index % sentences.count]
            return HeardWindow(
                heard: Transcription(text: text), corrected: .unchanged(text),
                span: .seconds(index * 5)..<(.seconds(index * 5 + 5)))
        }
    }

    /// The median of `runs` timings of `work` in this thread's CPU time, which a busy machine does not inflate, in milliseconds.
    private static func medianMilliseconds(runs: Int = 7, _ work: () -> Void) -> Double {
        let timings = (0..<runs).map { _ in
            let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            work()
            return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1e6
        }.sorted()
        return timings[timings.count / 2]
    }

    @Test(
        "prints the cost of joining, splitting, laying out, finishing and the Latin check",
        arguments: [30, 120, 300])
    func wholeTextCost(seconds: Int) {
        let formatter = DestinationFormatter.standard(for: .document)
        let document = Situation(app: .unknown, insertion: .unknown, destination: .document)
        let windows = Self.windows(seconds: seconds)
        let whole = PieceJoiner.whole(windows, under: formatter, going: document)
        let text = whole.spoken.text
        let spoken = WordTokens.words(text, .display)
        let cut = PausedPlaces(in: whole.spoken, joints: whole.spokenJoints, atLeast: .seconds(0.8))
            .cut(text, saying: spoken, from: 0).map(\.text)
        let laid = PieceJoiner.laidOut(cut, under: formatter)
        let message = CleaningPipeline.message(for: formatter, situation: .unknown)
        let finished = message.run(Draft(keepingLineBreaks: laid)).text

        let join = Self.medianMilliseconds {
            _ = PieceJoiner.whole(windows, under: formatter, going: document)
        }
        let split = Self.medianMilliseconds { _ = whole.spoken.parts(TextParts.standard.ranges(of: spoken)) }
        let layout = Self.medianMilliseconds { _ = PieceJoiner.laidOut(cut, under: formatter) }
        let finish = Self.medianMilliseconds {
            _ = message.run(Draft(keepingLineBreaks: laid))
        }
        let latin = Self.medianMilliseconds { _ = LatinScript.enforced(finished) }
        let words = finished.split(separator: " ").count
        print(
            "WHOLETEXT seconds=\(seconds) words=\(words) "
                + "split=\(String(format: "%.2f", split))ms "
                + "layout=\(String(format: "%.2f", layout))ms "
                + "join=\(String(format: "%.2f", join))ms "
                + "message=\(String(format: "%.2f", finish))ms latin=\(String(format: "%.2f", latin))ms")
        #expect(words >= seconds * 2)
    }
}
