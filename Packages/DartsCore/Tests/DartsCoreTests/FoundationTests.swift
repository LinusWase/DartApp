import Foundation
import Testing
@testable import DartsCore

@Suite struct ConfidenceTests {
    @Test func wilsonIntervalMatchesHandValues() throws {
        let half = try #require(Proportion(successes: 5, attempts: 10).interval)
        #expect(abs(half.lowerBound - 0.2366) < 0.0001)
        #expect(abs(half.upperBound - 0.7634) < 0.0001)

        let none = try #require(Proportion(successes: 0, attempts: 10).interval)
        #expect(none.lowerBound == 0)
        #expect(abs(none.upperBound - 0.2775) < 0.0001)

        let all = try #require(Proportion(successes: 10, attempts: 10).interval)
        #expect(all.upperBound == 1)
        #expect(abs(all.lowerBound - 0.7225) < 0.0001)
    }

    @Test func zeroAttemptsGiveNoValues() {
        let empty = Proportion()
        #expect(empty.rate == nil)
        #expect(empty.interval == nil)
        #expect(empty.confidence == nil)
        #expect(Difference(empty, Proportion(successes: 5, attempts: 5)) == .unclear)
    }

    @Test func confidenceFromHalfWidth() {
        #expect(Confidence(halfWidth: 0.07) == .high)
        #expect(Confidence(halfWidth: 0.0701) == .medium)
        #expect(Confidence(halfWidth: 0.12) == .medium)
        #expect(Confidence(halfWidth: 0.13) == .low)
        #expect(Proportion(successes: 50, attempts: 200).confidence == .high)
        #expect(Proportion(successes: 3, attempts: 10).confidence == .low)
    }

    @Test func clearDifferenceNeedsSeparateIntervals() {
        let strong = Proportion(successes: 40, attempts: 100)
        let weak = Proportion(successes: 15, attempts: 100)
        #expect(Difference(strong, weak) == .higher)
        #expect(Difference(weak, strong) == .lower)
        #expect(Difference(Proportion(successes: 4, attempts: 10), Proportion(successes: 2, attempts: 10)) == .unclear)
    }

    @Test func meanEstimate() throws {
        let m = try #require(MeanEstimate([2, 4, 4, 4, 5, 5, 7, 9]))
        #expect(m.mean == 5)
        #expect(m.standardDeviation == 2)
        #expect(abs(m.standardError - 2 / 8.0.squareRoot()) < 1e-12)
        #expect(MeanEstimate([Double]()) == nil)
        let low = try #require(MeanEstimate(Array(repeating: 40.0, count: 30) + Array(repeating: 50.0, count: 30)))
        let high = try #require(MeanEstimate(Array(repeating: 60.0, count: 30) + Array(repeating: 70.0, count: 30)))
        #expect(Difference(high, low) == .higher)
    }

    @Test func gates() {
        #expect(Gate.accuracy.passes(30))
        #expect(!Gate.accuracy.passes(29))
        #expect(Gate.accuracy.progress(12) == "12/30")
        #expect(Gate.accuracy.progress(45) == "30/30")
    }
}

@Suite struct TargetTests {
    @Test func ringHits() {
        let t20 = Target(number: 20, ring: .triple)
        #expect(t20.isHit(by: .triple(20)))
        #expect(!t20.isHit(by: .single(20)))
        #expect(t20.isNumberHit(by: .single(20)))
        #expect(!t20.isHit(by: .triple(1)))
        #expect(!t20.isHit(by: .miss))

        let twenty = Target(number: 20)
        #expect(twenty.isHit(by: .single(20)) && twenty.isHit(by: .double(20)) && twenty.isHit(by: .triple(20)))
        #expect(twenty.segment == nil)
        #expect(twenty.label == "20")

        let bullArea = Target(number: 25)
        #expect(bullArea.isHit(by: .outerBull) && bullArea.isHit(by: .bull))
        let bull = Target(number: 25, ring: .double)
        #expect(bull.isHit(by: .bull) && !bull.isHit(by: .outerBull))
        #expect(bull.segment == .bull && bull.label == "Bull")
    }

    @Test func segmentRoundTrip() {
        for segment in Segment.allScoring {
            #expect(Target(segment: segment)?.segment == segment)
        }
        #expect(Target(segment: .miss) == nil)
        #expect(Target(segment: .bounceOut) == nil)
    }

    @Test func klockanTargets() {
        #expect(KlockanConfig().dartTarget(for: 7) == Target(number: 7))
        #expect(KlockanConfig(variant: .skip).dartTarget(for: 7) == Target(number: 7))
        #expect(KlockanConfig(variant: .doublesOnly).dartTarget(for: 7) == Target(number: 7, ring: .double))
        #expect(KlockanConfig(variant: .triplesOnly).dartTarget(for: 7) == Target(number: 7, ring: .triple))
        #expect(KlockanConfig(variant: .triplesOnly).dartTarget(for: 21) == Target(number: 25))
        #expect(KlockanConfig(innerBullOnly: true).dartTarget(for: 21) == Target(number: 25, ring: .double))
    }
}

@Suite struct DartboardLayoutTests {
    @Test func neighbours() {
        #expect(DartboardLayout.rightNeighbour(of: 20) == 1)
        #expect(DartboardLayout.leftNeighbour(of: 20) == 5)
        #expect(DartboardLayout.rightNeighbour(of: 5) == 20)
        #expect(DartboardLayout.leftNeighbour(of: 19) == 3)
        #expect(DartboardLayout.rightNeighbour(of: 19) == 7)
        #expect(Set(DartboardLayout.order) == Set(1...20))
    }

    @Test func angles() {
        #expect(DartboardLayout.centreAngle(of: 20) == 0)
        #expect(DartboardLayout.centreAngle(of: 6) == 90)
        #expect(DartboardLayout.centreAngle(of: 3) == 180)
        #expect(DartboardLayout.centreAngle(of: 11) == 270)
        for n in 1...20 {
            #expect(DartboardLayout.number(atAngle: DartboardLayout.centreAngle(of: n)) == n)
            #expect(DartboardLayout.number(atAngle: DartboardLayout.centreAngle(of: n) + 8.9) == n)
        }
        #expect(DartboardLayout.number(atAngle: -5) == 20)
        #expect(DartboardLayout.number(atAngle: 355) == 20)
        #expect(DartboardLayout.number(atAngle: 9.1) == 1)
    }

    @Test func segmentsByPosition() {
        #expect(DartboardLayout.segment(radius: 0, angle: 0) == .bull)
        #expect(DartboardLayout.segment(radius: 0.08, angle: 0) == .outerBull)
        #expect(DartboardLayout.segment(radius: 0.3, angle: 0) == .single(20))
        #expect(DartboardLayout.segment(radius: 0.6, angle: 0) == .triple(20))
        #expect(DartboardLayout.segment(radius: 0.8, angle: 90) == .single(6))
        #expect(DartboardLayout.segment(radius: 0.98, angle: 180) == .double(3))
        #expect(DartboardLayout.segment(radius: 1.1, angle: 0) == .miss)
    }
}

@Suite struct SessionTests {
    private static let anna = UUID()
    private static let erik = UUID()

    private func game(_ date: Date, players: [UUID]) -> GameAnalysis {
        GameAnalysis(gameID: UUID(), modeID: "x01", date: date, x01StartScore: 501,
                     players: players.map { PlayerGameAnalysis(playerID: $0) })
    }

    @Test func groupsByCalendarDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Stockholm"))
        func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
        }
        let games = [
            game(date(1, 12), players: [Self.anna, Self.erik]),
            game(date(1, 23, 59), players: [Self.anna]),
            game(date(2, 0, 1), players: [Self.anna]),
            game(date(2, 12), players: [Self.erik]),
            game(date(5, 12), players: [Self.anna]),
        ]
        let anna = Sessions.sessions(of: Self.anna, in: games, calendar: calendar)
        #expect(anna.map(\.games.count) == [2, 1, 1])
        #expect(anna[0].day == date(1, 0))
        #expect(anna[1].day == date(2, 0))
        let erik = Sessions.sessions(of: Self.erik, in: games, calendar: calendar)
        #expect(erik.map(\.games.count) == [1, 1])
        #expect(Sessions.sessions(of: UUID(), in: games, calendar: calendar).isEmpty)
        #expect(Sessions.sessions(of: Self.anna, in: [], calendar: calendar).isEmpty)
    }
}
