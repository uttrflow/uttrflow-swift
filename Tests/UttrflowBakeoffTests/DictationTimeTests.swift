// Tests how the dictation-time command sorts pieces by length and counts the ones answered in time.
import Testing
import UttrflowEval

@testable import uttrflow_bakeoff

struct DictationTimeTests {
    @Test("short pieces and pieces near 30 s are timed apart, and a refused answer still costs its wait")
    func slicesByLength() {
        let rows = [
            DictationTimeRow(words: 10, seconds: 0.5, isAnswered: true),
            DictationTimeRow(words: 75, seconds: 1.5, isAnswered: true),
            DictationTimeRow(words: 60, seconds: 4, isAnswered: false),
        ]
        let columns = DictationTimeReport(rows: rows).lines.dropFirst().map {
            $0.split(separator: " ").map(String.init)
        }
        #expect(columns[0] == ["short", "1", "100%", "0.50s", "0.50s", "0.50s", "100%"])
        #expect(
            columns[1] == ["20", "to", "30", "s", "2", "50%", "1.50s", "4.00s", "4.00s", "50%"])
    }

    @Test("no piece of a length prints dashes, not a time")
    func emptySlice() {
        #expect(DictationTimeReport(rows: []).lines.allSatisfy { !$0.contains("0.00s") })
    }

    @Test("the long dictations hold pieces near 30 s to time")
    func corpusHasLongPieces() {
        let words = LongDictation.all.flatMap(\.heard).map { $0.text.split(separator: " ").count }
        #expect(words.count { $0 >= DictationTimeReport.longPieceWords } >= 20)
    }

    @Test("an unknown model is refused before anything loads")
    func unknownModel() {
        #expect(throws: (any Error).self) { try DictationTime.parse(["--model", "nothing"]) }
    }
}
