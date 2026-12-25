// The percentile the timing and gap reports share.

/// Percentiles by nearest rank, so every answer is a value that was measured.
public enum NearestRank {
    /// The nearest-rank percentile of `values`, or `nil` when there are none.
    public static func percentile(_ values: [Double], _ fraction: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let rank = Int((fraction * Double(sorted.count)).rounded(.up)) - 1
        return sorted[Swift.min(sorted.count - 1, Swift.max(0, rank))]
    }
}
