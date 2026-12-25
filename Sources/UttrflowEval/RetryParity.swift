// The recording a retry reads back, and the windows both it and a live dictation are decoded in.
public import UttrflowCore

/// How a retry's audio differs from the live recording, so the two can be decoded and compared.
public enum RetryParity {
    /// The samples a retry reads back: each one stored as 16-bit PCM and decoded as the recording file does.
    public static func roundTripped(_ samples: [Float]) -> [Float] {
        samples.map { Float(Int16(clampingAudioSample: $0)) / Float(Int16.max) }
    }

    /// The windows a finished recording is decoded in, live or on a retry.
    public static func retryPieces(
        _ samples: [Float], sampleRate: Int, windowing: SpeechWindowing = .standard
    ) -> [Range<Int>] {
        let windows = windowing.windows(in: samples, sampleRate: sampleRate)
        return windows.isEmpty ? [samples.indices] : windows
    }
}
