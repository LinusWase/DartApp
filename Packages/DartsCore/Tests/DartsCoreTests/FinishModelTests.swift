import Foundation
import Testing
@testable import DartsCore

/// The personal finish probability (E2): the segment model, the dynamic program and the legality of all routes.
@Suite struct FinishModelTests {
    static func spread(_ hit: Double, darts: Int = 200, aiming segment: Segment) -> SegmentModel.Spread {
        // The rest of the standard spread, scaled so that the sum stays 1.
        let standard = SegmentModel.standard(aiming: segment)
        let rest = 1 - standard.hit
        let scale = rest == 0 ? 0 : (1 - hit) / rest
        return .init(hit: hit, sameNumber: standard.sameNumber * scale, left: standard.left * scale,
                     right: standard.right * scale, miss: standard.miss * scale, darts: darts)
    }

    /// Models for the legality tests: standard, a strong D16, weak doubles, a strong T19 and a strong bull.
    static let models: [SegmentModel] = {
        var strongD16 = SegmentModel()
        var weak = SegmentModel()
        var t19 = SegmentModel()
        var bull = SegmentModel()
        var d = SegmentModel.standard(aiming: .double(1))
        for n in 1...20 {
            d = spread(0.05, aiming: .double(n))
            weak = SegmentModel(spreads: weak.spreads.merging([.double(n): d]) { $1 })
            strongD16 = SegmentModel(spreads: strongD16.spreads.merging([.double(n): spread(n == 16 ? 0.6 : 0.1, aiming: .double(n)),
                                                                          .single(n): spread(0.9, aiming: .single(n))]) { $1 })
        }
        t19 = SegmentModel(spreads: [.triple(19): spread(0.5, aiming: .triple(19)), .triple(20): spread(0.05, aiming: .triple(20))])
        bull = SegmentModel(spreads: [.bull: spread(0.7, aiming: .bull), .outerBull: spread(0.9, aiming: .outerBull)])
        return [SegmentModel(), strongD16, weak, t19, bull]
    }()

    @Test func outcomesSumToOne() {
        for model in Self.models {
            for aim in FinishPlanner.aims {
                let total = model.outcomes(aiming: aim).reduce(0) { $0 + $1.probability }
                #expect(abs(total - 1) < 1e-9, "\(aim.code)")
            }
        }
    }

    /// Each route sums to the score, uses at most the darts left, finishes under the out rule, and never leaves
    /// a score that busts on the way. A route exists exactly when the standard calculator has one.
    @Test(arguments: OutRule.allCases)
    func routesAreLegal(outRule: OutRule) {
        let lowest = outRule == .straight ? 1 : 2
        for model in Self.models {
            let finish = FinishPlanner(outRule: outRule, model: model)
            let planner = CheckoutPlanner(outRule: outRule, profile: nil, finish: finish)
            for dartsLeft in 1...3 {
                for remaining in 1...180 {
                    let standard = CheckoutCalculator.route(remaining: remaining, dartsLeft: dartsLeft, outRule: outRule)
                    for route in [finish.route(remaining: remaining, dartsLeft: dartsLeft),
                                  planner.route(remaining: remaining, dartsLeft: dartsLeft)] {
                        #expect((route == nil) == (standard == nil), "\(outRule) \(remaining) with \(dartsLeft)")
                        guard let route else { continue }
                        #expect(route.count <= dartsLeft)
                        #expect(route.reduce(0) { $0 + $1.score } == remaining)
                        #expect(outRule.finishes(with: route.last!), "\(outRule) \(remaining): \(route.map(\.code))")
                        var rest = remaining
                        for dart in route.dropLast() {
                            #expect(dart.isHit)
                            rest -= dart.score
                            #expect(rest >= lowest, "\(outRule) \(remaining): \(route.map(\.code))")
                        }
                    }
                }
            }
        }
    }

    @Test func probabilitiesAreBetweenZeroAndOne() {
        let finish = FinishPlanner(outRule: .double, model: SegmentModel())
        #expect(finish.finishProbability(remaining: 1, dartsLeft: 3) == 0)
        #expect(finish.finishProbability(remaining: 169, dartsLeft: 3) == 0, "Bogey number")
        #expect(finish.finishProbability(remaining: 40, dartsLeft: 1) == 0.25)
        let p = finish.finishProbability(remaining: 40, dartsLeft: 3)
        #expect(p > 0.25 && p < 1)
        // More darts never lower the probability.
        for r in 2...170 {
            #expect(finish.finishProbability(remaining: r, dartsLeft: 2) >= finish.finishProbability(remaining: r, dartsLeft: 1))
            #expect(finish.finishProbability(remaining: r, dartsLeft: 3) >= finish.finishProbability(remaining: r, dartsLeft: 2))
        }
    }

    @Test func strongDoubleChangesTheRoute() {
        let model = Self.models[1]
        let finish = FinishPlanner(outRule: .double, model: model)
        let planner = CheckoutPlanner(outRule: .double, profile: nil, finish: finish)
        // 40 is D20 for the standard chart; this player hits D16 six times as often.
        #expect(CheckoutCalculator.route(remaining: 40, dartsLeft: 2, outRule: .double) == [.double(20)])
        let route = planner.route(remaining: 40, dartsLeft: 2)
        #expect(route?.last == .double(16), "\(route?.map(\.code) ?? [])")
    }

    @Test func noDataGivesTheStandardRoutes() {
        let planner = CheckoutPlanner(outRule: .double, profile: nil, finish: FinishPlanner(outRule: .double, model: SegmentModel()))
        for d in 1...3 {
            for r in 2...170 {
                #expect(planner.route(remaining: r, dartsLeft: d)
                        == CheckoutCalculator.route(remaining: r, dartsLeft: d, outRule: .double))
            }
        }
    }

    @Test func outcomeClasses() {
        #expect(SegmentModel.outcomeClass(of: .double(16), aiming: .double(16)) == 0)
        #expect(SegmentModel.outcomeClass(of: .single(16), aiming: .double(16)) == 1)
        #expect(SegmentModel.outcomeClass(of: .single(8), aiming: .double(16)) == 2 || SegmentModel.outcomeClass(of: .single(8), aiming: .double(16)) == 3)
        #expect(SegmentModel.outcomeClass(of: .miss, aiming: .double(16)) == 4)
        #expect(SegmentModel.outcomeClass(of: .single(1), aiming: .triple(20)) != 4, "1 is a neighbour of 20")
        #expect(SegmentModel.outcomeClass(of: .outerBull, aiming: .bull) == 1)
        #expect(SegmentModel.outcomeClass(of: .single(20), aiming: .bull) == 4)
    }

    @Test func learnedShrinksToTheStandardModel() {
        // Klockan "Doubles only": the targets are known doubles.
        let anna = UUID()
        let config = KlockanConfig(variant: .doublesOnly)
        var darts: [Segment] = []
        // 5 darts at D1 (4 outside, then the hit), then 1 dart at D2.
        darts += [.miss, .miss, .miss, .miss, .double(1), .miss]
        let input = StatsGameInput(id: UUID(), modeID: KlockanState.modeID, configData: try! JSONEncoder().encode(config),
                                   playerIDs: [anna], date: .now, darts: darts)
        let game = GameAnalysis.analyze(input)!
        let model = SegmentModel.learned(playerID: anna, analyses: [game])
        let spread = model.spread(aiming: .double(1))
        #expect(model.darts(at: .double(1)) == 5)
        // (1 hit + 15 × 0.25) ÷ (5 + 15) = 0.2375.
        #expect(abs(spread.hit - 0.2375) < 1e-9)
        #expect(model.darts(at: .double(2)) == 1, "The dart after the hit aims at D2")
        #expect(model.hits(at: .double(1)) == 1 && model.hits(at: .double(2)) == 0 && model.hits(at: .double(3)) == 0)
    }
}
