// Tests the audio a retry reads back and the windows a finished recording is decoded in.
import Foundation
import Testing
import UttrflowCore
import UttrflowEval

@Suite("RetryParity")
struct RetryParityTests {
    private let rate = 16_000

    /// Alternating tone and silence, the shape of sentences with pauses between them.
    private func passage(_ parts: [(seconds: Double, loud: Bool)]) -> [Float] {
        parts.flatMap { part in
            let count = Int(part.seconds * Double(rate))
            return part.loud
                ? (0..<count).map { Float(sin(Double($0) * 0.2)) * 0.3 } : [Float](repeating: 0, count: count)
        }
    }

    @Test func aRoundTripKeepsSixteenBitPrecision() {
        let samples: [Float] = [0, 0.5, -0.5, 1, -1, 2, 0.00001]
        let stored = RetryParity.roundTripped(samples)
        #expect(stored[0] == 0)
        #expect(abs(stored[1] - 0.5) < 1 / 32_767)
        #expect(stored[3] == 1)
        #expect(stored[5] == 1)
        #expect(stored[6] == 0)
    }

    @Test func piecesCoverTheWholeRecordingInOrder() {
        let samples = passage([(14, true), (1.2, false), (12, true), (1.2, false), (16, true)])
        let pieces = RetryParity.retryPieces(samples, sampleRate: rate)
        #expect(pieces.first?.lowerBound == 0)
        #expect(pieces.last?.upperBound == samples.count)
        #expect(zip(pieces, pieces.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
        #expect(pieces.count > 1)
        #expect(RetryParity.retryPieces(RetryParity.roundTripped(samples), sampleRate: rate) == pieces)
    }

    @Test func aRecordingTooShortToCutIsOnePiece() {
        let samples = passage([(2, true)])
        #expect(RetryParity.retryPieces(samples, sampleRate: rate) == [0..<samples.count])
    }

    @Test func silenceIsStillOnePiece() {
        let samples = [Float](repeating: 0, count: rate)
        #expect(RetryParity.retryPieces(samples, sampleRate: rate) == [0..<samples.count])
    }
}
