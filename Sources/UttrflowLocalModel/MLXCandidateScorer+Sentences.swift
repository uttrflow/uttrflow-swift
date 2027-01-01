public import UttrflowAI
import MLX
import MLXLMCommon
import MLXNN

extension MLXCandidateScorer {
    /// How this model settles sound-alikes, for the one it was measured on.
    public nonisolated var tuning: TidyTuning? {
        model.soundAlikeLead.map { lead in
            TidyTuning(lead: lead) { [self] lines in await logLikelihoods(of: lines) }
        }
    }

    /// The most lines read in one pass, so a long dictation full of sound-alikes cannot fill the GPU's memory with logits.
    private static let linesPerPass = 16

    /// The log-likelihood of each line, read after a line break so its first word is judged as an opening; empty with no model, or once cancelled.
    func logLikelihoods(of lines: [String]) async -> [Double] {
        guard let container, !lines.isEmpty else { return [] }
        beginPass()
        defer { endPass() }
        var totals: [Double] = []
        for start in stride(from: 0, to: lines.count, by: Self.linesPerPass) {
            guard !Task.isCancelled else { return [] }
            let batch = Array(lines[start..<min(start + Self.linesPerPass, lines.count)])
            totals += await container.perform { Self.totals(of: batch, in: $0) }
        }
        return totals
    }

    /// Each line's summed log-probability from one padded pass, every token read from the row before it.
    private static func totals(of lines: [String], in context: ModelContext) -> [Double] {
        let ids = lines.map { context.tokenizer.encode(text: "...\n" + $0) }
        let longest = ids.map(\.count).max() ?? 0
        guard longest > 1 else { return [Double](repeating: 0, count: lines.count) }
        let padded = ids.flatMap { $0 + [Int](repeating: 0, count: longest - $0.count) }
        let tokens = MLXArray(padded.map(Int32.init)).reshaped([ids.count, longest])
        let output = context.model(
            LMInput.Text(tokens: tokens), cache: context.model.newCache(parameters: nil), state: nil)
        let rows = logSoftmax(output.logits[0..., 0..<(longest - 1), 0...].asType(.float32), axis: -1)
        let next = tokens[0..., 1...].expandedDimensions(axis: -1)
        let taken = takeAlong(rows, next, axis: -1).squeezed(axis: -1)
        let isSaid = MLXArray(ids.flatMap { line in (1..<longest).map { $0 < line.count ? Float(1) : 0 } })
            .reshaped([ids.count, longest - 1])
        return (taken * isSaid).sum(axis: -1).asArray(Float.self).map(Double.init)
    }
}
