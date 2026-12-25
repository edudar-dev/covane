extension RunTotals {
    /// The run to compare a new report with, chosen from the runs published so far
    /// (DECISIONS.md D6, D9): the newest by `date` among those with complete coverage (D8).
    /// Nil when there is none, so the report is built without deltas.
    public static func baseline(among publishedRuns: [RunTotals]) -> RunTotals? {
        publishedRuns.filter(\.hasCompleteCoverage).max { $0.date < $1.date }
    }
}
