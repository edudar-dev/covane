/// Chooses the series colours a project left unset, from a hand-picked list, for a scheme
/// that the default ones may collide with (docs/DECISIONS.md, D4).
enum SeriesColourChoice {
    /// The series with a colour of their own; conditions are drawn in the text colour.
    static let roles = ["lines", "regions", "branches"]

    /// The least OKLab difference that separates two colours in normal vision.
    static let minimumDifference = 0.07
    /// The same as a colour-blind reader sees them, whose colours lie closer: just under
    /// the closest of the default series and link.
    private static let minimumSimulatedDifference = 0.04
    /// The `separation` from which two colours are told apart.
    static let separated = 1.0

    /// Blue, indigo, plum and brown, beside the defaults. No greens or ambers, which read
    /// as coverage.
    private static let alternatives = [
        "light": ["#1668dc", "#27408b", "#86207e", "#7d5538"],
        "dark": ["#4f9dff", "#a9c1ff", "#e3a1ee", "#c4a187"],
    ]

    /// The colours a theme's series are chosen from: each role's default in the order of
    /// `roles`, then the alternatives.
    static func candidates(for theme: String) -> [ReportColour] {
        let defaults = ThemePalette.defaults(for: theme)
        return (roles.compactMap { defaults[$0] } + (alternatives[theme] ?? []))
            .compactMap { ReportColour(hex: $0) }
    }

    /// How far apart two colours are, as a multiple of the least that separates them, in
    /// whichever of normal and colour-blind vision brings them closest.
    static func separation(_ one: ReportColour, _ other: ReportColour) -> Double {
        ColourDeficiency.allCases.reduce(one.difference(from: other) / minimumDifference) {
            closest, deficiency in
            let seen = one.seen(with: deficiency).difference(from: other.seen(with: deficiency))
            return min(closest, seen / minimumSimulatedDifference)
        }
    }

    /// Colours for `roles` that are apart from `others` and from each other: the first such
    /// set, trying these roles' own defaults before the other candidates. Where there is
    /// none, the last role takes the clash and the earlier ones are chosen without it, so
    /// list `roles` from the one most often drawn. A role takes its default where that is
    /// among those chosen.
    static func colours(
        for roles: [String], theme: String, apartFrom others: [ReportColour]
    ) -> [String: ReportColour] {
        let candidates = candidates(for: theme)
        // The closest pair decides, then the next closest, so that one unavoidable clash
        // still leaves the other colours apart. Distance past `separated` is not counted:
        // it helps no reader, and would trade a default for one of two alike blues.
        // The default of a series the project set has no claim ahead of another's.
        let own = Self.roles.indices.filter { roles.contains(Self.roles[$0]) }
        let order = own + candidates.indices.filter { !own.contains($0) }
        var best: (indices: [Int], separations: [Double]) = ([], [])
        for indices in choices(of: roles.count, from: order[...]) {
            let picked = indices.map { candidates[$0] }
            let separations = picked.enumerated().flatMap { offset, colour in
                (others + picked.dropFirst(offset + 1)).map {
                    min(separation(colour, $0), separated)
                }
            }.sorted()
            if best.indices.isEmpty || best.separations.lexicographicallyPrecedes(separations) {
                best = (indices, separations)
            }
        }
        // Not every run records Branches: a clash there may never be drawn.
        if roles.count > 1, let last = roles.last,
            best.separations.contains(where: { $0 < separated })
        {
            let earlier = colours(for: Array(roles.dropLast()), theme: theme, apartFrom: others)
            let later = colours(for: [last], theme: theme, apartFrom: others + earlier.values)
            return earlier.merging(later) { kept, _ in kept }
        }
        return assignment(of: best.indices, to: roles).mapValues { candidates[$0] }
    }

    /// Every way to take `count` of the indices, keeping their order.
    private static func choices(of count: Int, from indices: ArraySlice<Int>) -> [[Int]] {
        guard count > 0 else { return [[]] }
        return indices.indices.flatMap { position in
            choices(of: count - 1, from: indices[(position + 1)...]).map {
                [indices[position]] + $0
            }
        }
    }

    private static func assignment(of indices: [Int], to roles: [String]) -> [String: Int] {
        var assigned: [String: Int] = [:]
        for role in roles {
            if let preferred = Self.roles.firstIndex(of: role), indices.contains(preferred) {
                assigned[role] = preferred
            }
        }
        var spare = indices.filter { !assigned.values.contains($0) }.makeIterator()
        for role in roles where assigned[role] == nil {
            assigned[role] = spare.next()
        }
        return assigned
    }
}
