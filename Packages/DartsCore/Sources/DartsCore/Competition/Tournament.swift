import Foundation

/// The configuration of an X01 knockout tournament (C5). Each match is a normal X01 game of two players.
public struct TournamentConfig: GameConfig {
    /// The permitted numbers of players.
    public static let playerCountRange = 3...8

    /// The rules of each match: start score, in and out rule. `format` and `startScores` are not used:
    /// each round has its own legs target, and a tournament has no handicap.
    public var x01: X01Config
    /// The legs target of each round, from the first round to the final.
    public var rounds: [MatchTarget]

    public init(x01: X01Config, rounds: [MatchTarget]) {
        self.x01 = x01
        self.rounds = rounds
    }

    /// The X01 configuration of a match in `round`.
    public func matchConfig(round: Int) -> X01Config {
        X01Config(startScore: x01.startScore, inRule: x01.inRule, outRule: x01.outRule,
                  format: MatchFormat(legs: rounds[min(round, rounds.count - 1)]))
    }

    /// The setup default: 501 Double Out, first to 2 legs, the final first to 3 legs.
    /// The setup keeps a target for each of the 3 possible rounds; `forPlayers` uses the last ones.
    public static let standard = TournamentConfig(x01: X01Config(startScore: 501),
                                                  rounds: [.firstTo(2), .firstTo(2), .firstTo(3)])

    /// True if the rules and the legs targets can be played (1 to 3 rounds), for any number of players.
    public var isValid: Bool {
        x01.isValid && x01.startScores == nil && (1...3).contains(rounds.count) && rounds.allSatisfy(\.isValid)
    }

    /// True if the configuration fits `playerCount` players: one legs target for each round.
    public func isValid(playerCount: Int) -> Bool {
        Self.playerCountRange.contains(playerCount) && isValid
            && rounds.count == Bracket.roundCount(playerCount: playerCount)
    }

    /// The configuration for `playerCount` players: the last legs targets, one for each round
    /// (with 4 places: the semi-finals and the final).
    public func forPlayers(_ playerCount: Int) -> TournamentConfig {
        var config = self
        config.rounds = Array(rounds.suffix(Bracket.roundCount(playerCount: playerCount)))
        return config
    }
}

/// One match of a bracket, by round (0 = first round) and index in the round (from the top).
public struct MatchKey: Hashable, Sendable, Comparable, Codable {
    public var round: Int
    public var index: Int

    public init(round: Int, index: Int) {
        self.round = round
        self.index = index
    }

    public static func < (lhs: MatchKey, rhs: MatchKey) -> Bool { (lhs.round, lhs.index) < (rhs.round, rhs.index) }
}

/// A knockout bracket (C5, `docs/SPEC.md` §6.6). The players are seeds in the given order (seed 1 first).
///
/// - The bracket has 4 places for 3–4 players and 8 places for 5–8 players.
/// - The first round uses the standard seeding (1 v 8, 4 v 5, 2 v 7, 3 v 6; with 4 places 1 v 4, 2 v 3).
///   A place without a player is a bye: the top seeds get the byes and go to the next round without a match.
/// - The winner of match `index` in a round plays match `index / 2` of the next round.
/// - The bracket comes from the results only (`winners`); nothing else is stored.
public struct Bracket: Hashable, Sendable {
    /// The number of players.
    public let playerCount: Int
    /// The winner (player index) of each decided match.
    public let winners: [MatchKey: Int]

    public init(playerCount: Int, winners: [MatchKey: Int] = [:]) {
        self.playerCount = playerCount
        self.winners = winners
    }

    /// The places of the bracket: 4 or 8.
    public static func size(playerCount: Int) -> Int { playerCount <= 4 ? 4 : 8 }

    /// The rounds: 2 with 4 places, 3 with 8 places.
    public static func roundCount(playerCount: Int) -> Int { size(playerCount: playerCount) == 4 ? 2 : 3 }

    public var size: Int { Self.size(playerCount: playerCount) }
    public var roundCount: Int { Self.roundCount(playerCount: playerCount) }

    /// The seed of each place in the first round, from the top (seed 1 = player index 0).
    private var seedOrder: [Int] { size == 4 ? [1, 4, 2, 3] : [1, 8, 4, 5, 2, 7, 3, 6] }

    /// The number of matches in a round.
    public func matchCount(round: Int) -> Int { size >> (round + 1) }

    /// All matches, in round order.
    public var matches: [MatchKey] {
        (0..<roundCount).flatMap { round in (0..<matchCount(round: round)).map { MatchKey(round: round, index: $0) } }
    }

    /// The final.
    public var final: MatchKey { MatchKey(round: roundCount - 1, index: 0) }

    /// The two sides of a match: a player index, or `nil` when the side is not known yet or is a bye.
    public func sides(of match: MatchKey) -> [Int?] {
        if match.round == 0 {
            return [0, 1].map { side in
                let seed = seedOrder[match.index * 2 + side]
                return seed <= playerCount ? seed - 1 : nil
            }
        }
        return [0, 1].map { side in winner(of: MatchKey(round: match.round - 1, index: match.index * 2 + side)) }
    }

    /// True for a first-round match with a bye (one side has no player).
    public func isBye(_ match: MatchKey) -> Bool {
        match.round == 0 && sides(of: match).contains(nil)
    }

    /// The winner of a match: the stored winner, or the only player of a bye.
    public func winner(of match: MatchKey) -> Int? {
        if isBye(match) { return sides(of: match).compactMap { $0 }.first }
        return winners[match]
    }

    /// True if both players of the match are known and the match has no winner yet.
    public func isPlayable(_ match: MatchKey) -> Bool {
        winner(of: match) == nil && sides(of: match).allSatisfy { $0 != nil }
    }

    /// The playable matches, in round order. The first one is "the next match".
    public var playableMatches: [MatchKey] { matches.filter(isPlayable) }

    /// The winner of the tournament, or `nil`.
    public var champion: Int? { winner(of: final) }

    /// The round title: "Final", "Semi-Finals", "Quarter-Finals".
    public func title(round: Int) -> String {
        switch roundCount - round {
        case 1: "Final"
        case 2: "Semi-Finals"
        default: "Quarter-Finals"
        }
    }

    /// True if `winner` can be the winner of `match`: the match is playable and the player is one of its sides.
    public func accepts(_ winner: Int, for match: MatchKey) -> Bool {
        isPlayable(match) && sides(of: match).contains(winner)
    }

    /// The bracket from games: each game gives its match, its two players (indexes in the tournament) and its
    /// winner. Results that do not fit (a match that is not playable, or a wrong player) are left out.
    public static func from(playerCount: Int, results: [(match: MatchKey, winner: Int)]) -> Bracket {
        var bracket = Bracket(playerCount: playerCount)
        for result in results.sorted(by: { $0.match < $1.match }) where bracket.accepts(result.winner, for: result.match) {
            var winners = bracket.winners
            winners[result.match] = result.winner
            bracket = Bracket(playerCount: playerCount, winners: winners)
        }
        return bracket
    }
}
