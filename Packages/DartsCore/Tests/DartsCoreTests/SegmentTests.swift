import Foundation
import Testing
@testable import DartsCore

@Suite struct SegmentTests {
    @Test func scoresAndMultipliers() {
        #expect(Segment.miss.score == 0)
        #expect(Segment.bounceOut.score == 0)
        #expect(Segment.single(19).score == 19)
        #expect(Segment.double(19).score == 38)
        #expect(Segment.triple(19).score == 57)
        #expect(Segment.outerBull.score == 25)
        #expect(Segment.bull.score == 50)
        #expect(Segment.bull.isDouble)
        #expect(!Segment.outerBull.isDouble)
        #expect(Segment.triple(1).isTriple)
        #expect(!Segment.miss.isHit)
        #expect(!Segment.bounceOut.isHit)
        #expect(Segment.single(1).isHit)
        #expect(Segment.bull.number == 25)
        #expect(Segment.miss.number == nil)
    }

    @Test func validity() {
        #expect(Segment.single(20).isValid)
        #expect(!Segment.single(0).isValid)
        #expect(!Segment.double(21).isValid)
        #expect(!Segment.triple(25).isValid)
    }

    @Test func allSegments() {
        #expect(Segment.allScoring.count == 62)
        #expect(Segment.all.count == 64)
        #expect(Set(Segment.all).count == 64)
        #expect(Segment.all.allSatisfy { $0.isValid })
    }

    @Test func codeRoundTripForAllSegments() {
        for segment in Segment.all {
            #expect(Segment(code: segment.code) == segment)
        }
        #expect(Segment.bull.code == "D25")
        #expect(Segment.outerBull.code == "S25")
        #expect(Segment.bounceOut.code == "BO")
    }

    @Test(arguments: ["", "X1", "S0", "S21", "T25", "D", "s20", "S 20", "MISS"])
    func invalidCodes(code: String) {
        #expect(Segment(code: code) == nil)
    }

    @Test func codableUsesCodes() throws {
        let data = try JSONEncoder().encode([Segment.triple(20), .bull, .miss])
        #expect(String(decoding: data, as: UTF8.self) == #"["T20","D25","M"]"#)
        let decoded = try JSONDecoder().decode([Segment].self, from: data)
        #expect(decoded == [.triple(20), .bull, .miss])
        let invalid = Data(#"["T21"]"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([Segment].self, from: invalid) }
    }

    @Test func labels() {
        #expect(Segment.miss.label == "0")
        #expect(Segment.bounceOut.label == "B")
        #expect(Segment.single(5).label == "5")
        #expect(Segment.double(16).label == "D16")
        #expect(Segment.triple(20).label == "T20")
        #expect(Segment.outerBull.label == "25")
        #expect(Segment.bull.label == "Bull")
    }

    @Test func visitHoldsUpToThreeDarts() {
        var visit = Visit()
        #expect(visit.count == 0 && visit[0] == nil)
        visit.append(.triple(20))
        visit.append(.single(19))
        #expect(visit.count == 2)
        #expect(visit[1] == .single(19))
        #expect(visit[2] == nil)
        #expect(visit.faceTotal == 79)
        #expect(visit.segments == [.triple(20), .single(19)])
        #expect(!visit.isComplete)
        visit.append(.bull)
        #expect(visit.isComplete)
    }
}
