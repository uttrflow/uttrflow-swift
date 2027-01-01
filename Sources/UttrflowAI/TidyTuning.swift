/// What one model was measured to need before it tidies dictation: how it weighs two sentences, and how sure it must be. See `Docs/cleanup.md`.
public struct TidyTuning: Sendable {
    /// How much likelier, in natural log, a sentence must be with a sound-alike before the word heard is replaced.
    public let lead: Double
    /// The log-likelihood of each line read alone, in order; empty when the model cannot answer.
    public let logLikelihoods: @Sendable ([String]) async -> [Double]

    public init(lead: Double, logLikelihoods: @escaping @Sendable ([String]) async -> [Double]) {
        self.lead = lead
        self.logLikelihoods = logLikelihoods
    }
}
