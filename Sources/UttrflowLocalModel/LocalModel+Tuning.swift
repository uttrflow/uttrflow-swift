extension LocalModel {
    /// The lead a sound-alike needs under this model, or nil for one nobody measured, which then tidies with no corrections around it. See `Docs/bakeoff.md`.
    var soundAlikeLead: Double? { self == .qwen35Small ? 3 : nil }
}
