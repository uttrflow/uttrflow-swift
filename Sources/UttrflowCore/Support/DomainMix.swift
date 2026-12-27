// The share of a person's dictated words that went into each kind of destination, projected from the style rows.

/// What the person dictates into, computed on read from `StyleSignals`' word counts; it writes no row of its own.
public enum DomainMix {
    /// Fewer words than this in all, and no mix is claimed, so a few dictations do not read as a habit.
    public static let minimumWords = 200

    /// The share of a person's words that go to code editors, terminals and SQL editors before software is their usual topic; provisional until measured on real mixes.
    package static let usualShare = 0.25

    /// Whether a mix from ``project(_:)`` says this person usually dictates into software tools; false for an empty mix.
    package static func isUsuallySoftware(_ mix: [Destination: Double]) -> Bool {
        let tools: [Destination] = [.codeEditor, .terminal, .sqlEditor]
        return tools.compactMap { mix[$0] }.reduce(0, +) >= usualShare
    }

    /// Each destination's share of the dictated words, summing to 1; empty below ``minimumWords``.
    public static func project(_ rows: [EvidenceRow]) -> [Destination: Double] {
        var words: [Destination: Int] = [:]
        for row in rows where row.kind == .styleWords {
            guard let destination = Destination(rawValue: row.subject) else { continue }
            words[destination, default: 0] += row.weight
        }
        // Signed, as `StyleSignals.project` sums them; a destination's total is clamped, never one row.
        let kept = words.filter { $0.value > 0 }
        let total = kept.values.reduce(0, +)
        guard total >= minimumWords else { return [:] }
        return kept.mapValues { Double($0) / Double(total) }
    }
}
