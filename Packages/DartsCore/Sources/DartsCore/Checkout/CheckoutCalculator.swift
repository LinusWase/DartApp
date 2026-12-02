/// Calculates checkout suggestions for X01.
///
/// - Double Out: the curated chart `DoubleOutChart`. Each chart route uses the fewest darts,
///   so a route is available when its length is not more than the darts left.
///   With 3 darts left, `DoubleOutChart.threeDartSetups` replaces some routes (50, 101).
/// - Straight Out and Master Out: a search for the route with the fewest darts and the lowest cost.
///   The cost prefers common setup darts (singles, T20, T19, ...) and the finishing doubles
///   D20, D16, D8, D18, D12 and Bull.
///
/// All tables are calculated one time. A lookup does not allocate.
public enum CheckoutCalculator {
    /// The highest score that the calculator can finish (T20 T20 T20 with Straight Out or Master Out).
    public static let maximumScore = 180
    /// The highest score that 3 darts can finish with Double Out (T20 T20 Bull).
    public static let maximumFinish = 170

    /// The suggested route to finish `remaining` with at most `dartsLeft` darts, or `nil` if no route exists.
    public static func route(remaining: Int, dartsLeft: Int, outRule: OutRule) -> [Segment]? {
        guard (1...3).contains(dartsLeft), (1...maximumScore).contains(remaining) else { return nil }
        switch outRule {
        case .double:
            if dartsLeft == 3, let setup = DoubleOutChart.threeDartSetups[remaining] { return setup }
            guard remaining < DoubleOutChart.routes.count, let route = DoubleOutChart.routes[remaining],
                  route.count <= dartsLeft else { return nil }
            return route
        case .straight:
            return straightOutTables[dartsLeft - 1][remaining]
        case .master:
            return masterOutTables[dartsLeft - 1][remaining]
        }
    }

    private static let straightOutTables = makeTables(outRule: .straight)
    private static let masterOutTables = makeTables(outRule: .master)

    // MARK: - Search

    /// The segments in search order. When two routes have the same cost, the first one found wins.
    private static let searchOrder: [Segment] =
        (1...20).reversed().map { .triple($0) } + (1...20).reversed().map { .single($0) }
        + [.outerBull, .bull] + (1...20).reversed().map { .double($0) }

    /// The ranks of the finishing doubles. A lower rank is better.
    private static let doublePreference: [Int] = [20, 16, 8, 18, 12, 25, 10, 4, 2, 14, 6]

    /// The cost of a dart that sets up the finish.
    static func setupCost(_ segment: Segment) -> Int {
        switch segment {
        case .single: 0
        case .triple(let n): n >= 19 ? 0 : n >= 16 ? 1 : n >= 13 ? 2 : n >= 10 ? 3 : 5
        case .outerBull: 1
        case .bull, .double: 6
        case .miss, .bounceOut: Int.max
        }
    }

    /// The cost of the last dart of a route.
    static func finishCost(_ segment: Segment, outRule: OutRule) -> Int {
        switch outRule {
        case .straight:
            return setupCost(segment)
        case .double, .master:
            if segment.isDouble {
                return doublePreference.firstIndex(of: segment.number ?? 0) ?? doublePreference.count
            }
            // Master Out: a triple finish comes after the preferred doubles.
            return doublePreference.count + setupCost(segment)
        }
    }

    /// Table `[dartsLeft - 1][remaining]` for the out rule.
    private static func makeTables(outRule: OutRule) -> [[[Segment]?]] {
        let finishers = searchOrder.filter { outRule.finishes(with: $0) }
        var best = [[Segment]?](repeating: nil, count: maximumScore + 1)
        var bestCost = [Int](repeating: Int.max, count: maximumScore + 1)

        func consider(_ route: [Segment], cost: Int) {
            let total = route.reduce(0) { $0 + $1.score }
            guard total <= maximumScore else { return }
            if best[total] == nil || best[total]!.count > route.count
                || (best[total]!.count == route.count && cost < bestCost[total]) {
                best[total] = route
                bestCost[total] = cost
            }
        }

        var tables: [[[Segment]?]] = []
        // 1 dart.
        for f in finishers { consider([f], cost: finishCost(f, outRule: outRule)) }
        tables.append(best)
        // 2 darts.
        for a in searchOrder {
            for f in finishers {
                consider([a, f], cost: setupCost(a) + finishCost(f, outRule: outRule))
            }
        }
        tables.append(best)
        // 3 darts. The higher setup dart comes first.
        for (i, a) in searchOrder.enumerated() {
            for b in searchOrder[i...] {
                let setup = a.score >= b.score ? [a, b] : [b, a]
                for f in finishers {
                    consider(setup + [f], cost: setupCost(a) + setupCost(b) + finishCost(f, outRule: outRule))
                }
            }
        }
        tables.append(best)
        return tables
    }
}
