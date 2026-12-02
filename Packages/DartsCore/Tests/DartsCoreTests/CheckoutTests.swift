import Testing
@testable import DartsCore

@Suite struct CheckoutTests {
    static let bogeys: Set<Int> = [159, 162, 163, 165, 166, 168, 169]

    /// The fewest darts that can finish `score` under `outRule`, from a brute-force search.
    static func minimumDarts(_ score: Int, outRule: OutRule) -> Int? {
        let finishers = Segment.allScoring.filter { outRule.finishes(with: $0) }
        let values = Set(Segment.allScoring.map(\.score))
        let finishValues = Set(finishers.map(\.score))
        if finishValues.contains(score) { return 1 }
        if values.contains(where: { finishValues.contains(score - $0) }) { return 2 }
        for a in values { for b in values where finishValues.contains(score - a - b) { return 3 } }
        return nil
    }

    static func validate(_ route: [Segment], score: Int, dartsLeft: Int, outRule: OutRule) {
        let isSetup = dartsLeft == 3 && outRule == .double && DoubleOutChart.threeDartSetups[score] != nil
        #expect(!route.isEmpty && route.count <= dartsLeft, "\(score): \(route)")
        #expect(route.reduce(0) { $0 + $1.score } == score, "\(score): \(route) has the wrong sum")
        #expect(route.allSatisfy { $0.isHit && $0.isValid }, "\(score): \(route)")
        #expect(outRule.finishes(with: route.last!), "\(score): \(route) does not end on a correct dart")
        if isSetup {
            #expect(route.count == minimumDarts(score, outRule: outRule)! + 1, "\(score): \(route)")
        } else {
            #expect(route.count == minimumDarts(score, outRule: outRule), "\(score): \(route) does not use the fewest darts")
        }
    }

    /// The full Double Out table 2...170 with 3 darts.
    @Test func doubleOutChartIsCompleteAndValid() {
        for score in 2...170 {
            let route = CheckoutCalculator.route(remaining: score, dartsLeft: 3, outRule: .double)
            if Self.bogeys.contains(score) {
                #expect(route == nil, "\(score) is a bogey number")
            } else if let route {
                Self.validate(route, score: score, dartsLeft: 3, outRule: .double)
            } else {
                Issue.record("\(score) has no route")
            }
        }
    }

    @Test func doubleOutNoRouteOutsideRange() {
        for score in [-1, 0, 1, 171, 180, 501] {
            #expect(CheckoutCalculator.route(remaining: score, dartsLeft: 3, outRule: .double) == nil)
        }
        #expect(CheckoutCalculator.route(remaining: 40, dartsLeft: 0, outRule: .double) == nil)
        #expect(CheckoutCalculator.route(remaining: 40, dartsLeft: 4, outRule: .double) == nil)
    }

    @Test(arguments: [
        (170, "T20 T20 D25"), (167, "T20 T19 D25"), (164, "T20 T18 D25"), (161, "T20 T17 D25"),
        (160, "T20 T20 D20"), (141, "T20 T19 D12"), (121, "T17 T10 D20"), (110, "T20 D25"),
        (101, "T20 S1 D20"), (100, "T20 D20"), (99, "T19 S10 D16"), (81, "T19 D12"), (60, "S20 D20"),
        (50, "S10 D20"), (41, "S9 D16"), (40, "D20"), (32, "D16"), (3, "S1 D1"), (2, "D1"),
    ])
    func knownDoubleOutRoutes(score: Int, codes: String) {
        let expected = codes.split(separator: " ").map { Segment(code: String($0))! }
        #expect(CheckoutCalculator.route(remaining: score, dartsLeft: 3, outRule: .double) == expected)
    }

    @Test func doubleOutWithTwoDarts() {
        let twoDartBogeys: Set = [99, 102, 103, 105, 106, 108, 109]
        for score in 2...170 {
            let route = CheckoutCalculator.route(remaining: score, dartsLeft: 2, outRule: .double)
            if score <= 110 && !twoDartBogeys.contains(score) {
                if let route { Self.validate(route, score: score, dartsLeft: 2, outRule: .double) }
                else { Issue.record("\(score) has no 2-dart route") }
            } else {
                #expect(route == nil, "\(score) has no 2-dart finish")
            }
        }
    }

    @Test func setupRoutesOnlyWithThreeDarts() {
        #expect(CheckoutCalculator.route(remaining: 101, dartsLeft: 2, outRule: .double) == [.triple(17), .bull])
        #expect(CheckoutCalculator.route(remaining: 50, dartsLeft: 2, outRule: .double) == [.bull])
        #expect(CheckoutCalculator.route(remaining: 50, dartsLeft: 1, outRule: .double) == [.bull])
        #expect(CheckoutCalculator.route(remaining: 104, dartsLeft: 3, outRule: .double) == [.triple(18), .bull])
    }

    @Test func doubleOutWithOneDart() {
        for score in 1...170 {
            let route = CheckoutCalculator.route(remaining: score, dartsLeft: 1, outRule: .double)
            if (score <= 40 && score % 2 == 0) || score == 50 {
                #expect(route == [score == 50 ? .bull : .double(score / 2)])
            } else {
                #expect(route == nil, "\(score) has no 1-dart finish")
            }
        }
    }

    @Test(arguments: [OutRule.straight, .master])
    func otherOutRulesAreValidForAllDartsLeft(outRule: OutRule) {
        for dartsLeft in 1...3 {
            for score in 1...180 {
                let minimum = Self.minimumDarts(score, outRule: outRule)
                let route = CheckoutCalculator.route(remaining: score, dartsLeft: dartsLeft, outRule: outRule)
                if let minimum, minimum <= dartsLeft {
                    if let route { Self.validate(route, score: score, dartsLeft: dartsLeft, outRule: outRule) }
                    else { Issue.record("\(outRule) \(score) with \(dartsLeft) darts has no route") }
                } else {
                    #expect(route == nil, "\(outRule) \(score) with \(dartsLeft) darts")
                }
            }
        }
    }

    @Test func straightAndMasterOutExamples() {
        #expect(CheckoutCalculator.route(remaining: 180, dartsLeft: 3, outRule: .straight) == [.triple(20), .triple(20), .triple(20)])
        #expect(CheckoutCalculator.route(remaining: 180, dartsLeft: 3, outRule: .master) == [.triple(20), .triple(20), .triple(20)])
        #expect(CheckoutCalculator.route(remaining: 1, dartsLeft: 1, outRule: .straight) == [.single(1)])
        #expect(CheckoutCalculator.route(remaining: 20, dartsLeft: 1, outRule: .straight) == [.single(20)])
        #expect(CheckoutCalculator.route(remaining: 1, dartsLeft: 3, outRule: .master) == nil)
        #expect(CheckoutCalculator.route(remaining: 3, dartsLeft: 1, outRule: .master) == [.triple(1)])
        #expect(CheckoutCalculator.route(remaining: 40, dartsLeft: 1, outRule: .master) == [.double(20)])
        #expect(CheckoutCalculator.route(remaining: 160, dartsLeft: 3, outRule: .straight) == [.triple(20), .triple(20), .double(20)])
        #expect(CheckoutCalculator.route(remaining: 100, dartsLeft: 3, outRule: .straight) == [.triple(20), .double(20)])
        #expect(CheckoutCalculator.route(remaining: 161, dartsLeft: 3, outRule: .master) == [.triple(20), .triple(17), .bull])
        #expect(CheckoutCalculator.route(remaining: 90, dartsLeft: 3, outRule: .master) == [.triple(18), .double(18)])
    }

    @Test(arguments: [OutRule.straight, .master])
    func bullIsNeverASetupDartWhenATrebleWorks(outRule: OutRule) {
        for score in 2...180 {
            guard let route = CheckoutCalculator.route(remaining: score, dartsLeft: 3, outRule: outRule) else { continue }
            #expect(!route.dropLast().contains(.bull) || score > 160, "\(outRule) \(score): \(route)")
        }
    }
}
