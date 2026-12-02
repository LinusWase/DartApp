import Foundation

/// A small seeded random generator (SplitMix64). The same seed gives the same games.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// One generated game: valid for the engine of its mode, and completed (1st place decided).
public struct SampleGame: Sendable {
    public var modeID: String
    public var configData: Data
    /// Indexes into the player list of the generator, in throw order.
    public var playerIndices: [Int]
    public var date: Date
    public var darts: [Segment]
}

/// Generates realistic games for previews and performance tests. Each simulated player aims like
/// a pub player (checkout routes, T20, open Cricket numbers) and hits by skill. Not for real data.
public enum SampleGames {
    /// The numbers around the board, clockwise from 20.
    static let board = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]

    /// The result of a throw at `aim` by a player with `skill` (0...1).
    static func throwDart(at aim: Segment, skill: Double, rng: inout SeededRandom) -> Segment {
        let roll = Double.random(in: 0..<1, using: &rng)
        if roll < 0.015 { return .bounceOut }
        if roll < 0.03 + (1 - skill) * 0.04 { return .miss }
        let hitChance: Double = switch aim {
        case .triple: 0.12 + skill * 0.33
        case .double: 0.15 + skill * 0.35
        case .bull: 0.06 + skill * 0.2
        case .outerBull: 0.2 + skill * 0.3
        default: 0.75 + skill * 0.2
        }
        if Double.random(in: 0..<1, using: &rng) < hitChance { return aim }
        // Missed the aimed segment: mostly the single of the number, else a neighbour.
        guard let number = aim.number else { return .miss }
        if number == 25 {
            return Double.random(in: 0..<1, using: &rng) < 0.4 ? .outerBull : .single(board.randomElement(using: &rng)!)
        }
        if Double.random(in: 0..<1, using: &rng) < 0.6 { return .single(number) }
        let index = board.firstIndex(of: number)!
        let neighbour = board[(index + (Bool.random(using: &rng) ? 1 : board.count - 1)) % board.count]
        return Double.random(in: 0..<1, using: &rng) < 0.85 ? .single(neighbour)
            : (Bool.random(using: &rng) ? .triple(neighbour) : .double(neighbour))
    }

    /// Plays one game until 1st place (and sometimes further) and returns its darts.
    static func play<G: DartGame>(_ type: G.Type, config: G.Config, skills: [Double], playOn: Bool,
                                  rng: inout SeededRandom, aim: (G, Int) -> Segment) -> [Segment]? {
        var state = G(config: config, playerCount: skills.count)
        var darts: [Segment] = []
        while !state.isOver, darts.count < 4000 {
            if state.isFinished, !playOn { break }
            let p = state.currentPlayerIndex
            let segment = throwDart(at: aim(state, p), skill: skills[p], rng: &rng)
            guard state.play(segment) != nil else { return nil }
            darts.append(segment)
        }
        return state.isFinished ? darts : nil
    }

    static func aimX01(_ state: X01State, _ p: Int) -> Segment {
        if let route = state.checkoutRoute(forPlayer: p), let first = route.first { return first }
        let remaining = state.players[p].remaining
        if !state.players[p].hasOpened { return .double(20) }
        if remaining <= 60 { return .single(min(20, max(1, remaining - 32))) }
        return .triple(20)
    }

    static func aimCricket(_ state: CricketState, _ p: Int) -> Segment {
        let me = state.players[p]
        if let open = CricketTarget.numbers.indices.first(where: { me.marks[$0] < 3 }) {
            let number = CricketTarget.numbers[open]
            return number == 25 ? .bull : .triple(number)
        }
        // All closed: score on a number that an opponent has open.
        if let scoring = CricketTarget.numbers.indices.first(where: { !state.isDead(target: $0) }) {
            let number = CricketTarget.numbers[scoring]
            return number == 25 ? .bull : .triple(number)
        }
        return .triple(20)
    }

    static func aimKlockan(_ state: KlockanState, _ p: Int) -> Segment {
        let target = state.players[p].target
        if target >= KlockanState.bullTarget { return state.config.innerBullOnly ? .bull : .outerBull }
        return switch state.config.variant {
        case .standard: .single(target)
        case .skip: .triple(target)
        case .doublesOnly: .double(target)
        case .triplesOnly: .triple(target)
        }
    }

    /// Generates daily office games: `days` working days with `gamesPerDay` games, from `start`.
    /// About 60 % 501, 15 % 301, 10 % Cricket, 8 % Shanghai, 4 % Klockan and 3 % Treben, with 2 to 4 of `playerCount` players.
    public static func generate(days: Int, gamesPerDay: Int, playerCount: Int = 8, start: Date,
                                seed: UInt64 = 1) -> [SampleGame] {
        var rng = SeededRandom(seed: seed)
        let skills = (0..<playerCount).map { _ in Double.random(in: 0.25...0.8, using: &rng) }
        let encoder = JSONEncoder()
        var games: [SampleGame] = []
        var day = 0
        var calendarDay = 0
        while day < days {
            let date = start.addingTimeInterval(Double(calendarDay) * 86_400)
            calendarDay += 1
            if calendarDay % 7 == 5 || calendarDay % 7 == 6 { continue } // weekend
            day += 1
            for slot in 0..<gamesPerDay {
                let count = Int.random(in: 2...4, using: &rng)
                let players = Array((0..<playerCount).shuffled(using: &rng).prefix(count))
                let playerSkills = players.map { skills[$0] }
                let playOn = count >= 3 && Bool.random(using: &rng)
                let time = date.addingTimeInterval(Double(11 * 3600 + slot * 900))
                let kind = Int.random(in: 0..<100, using: &rng)
                var config = Data()
                var darts: [Segment]?
                var modeID = X01State.modeID
                switch kind {
                case 0..<75:
                    let x01 = X01Config(startScore: kind < 60 ? 501 : 301,
                                        format: MatchFormat(legs: Int.random(in: 0..<4, using: &rng) == 0 ? .firstTo(2) : .firstTo(1)))
                    config = try! encoder.encode(x01)
                    darts = play(X01State.self, config: x01, skills: playerSkills, playOn: playOn, rng: &rng, aim: aimX01)
                case 75..<85:
                    let cricket = CricketConfig(cutThroat: kind == 84)
                    config = try! encoder.encode(cricket)
                    modeID = CricketState.modeID
                    darts = play(CricketState.self, config: cricket, skills: playerSkills, playOn: playOn, rng: &rng,
                                 aim: aimCricket)
                case 85..<93:
                    let shanghai = ShanghaiConfig(rounds: 7)
                    config = try! encoder.encode(shanghai)
                    modeID = ShanghaiState.modeID
                    darts = play(ShanghaiState.self, config: shanghai, skills: playerSkills, playOn: playOn, rng: &rng) { state, _ in
                        .triple(state.target)
                    }
                case 93..<97:
                    let klockan = KlockanConfig(variant: kind == 96 ? .skip : .standard)
                    config = try! encoder.encode(klockan)
                    modeID = KlockanState.modeID
                    darts = play(KlockanState.self, config: klockan, skills: playerSkills, playOn: playOn, rng: &rng,
                                 aim: aimKlockan)
                default:
                    let treben = TrebenConfig()
                    config = try! encoder.encode(treben)
                    modeID = TrebenState.modeID
                    darts = play(TrebenState.self, config: treben, skills: playerSkills, playOn: playOn, rng: &rng) { _, _ in
                        .triple(20)
                    }
                }
                if let darts {
                    games.append(SampleGame(modeID: modeID, configData: config, playerIndices: players, date: time, darts: darts))
                }
            }
        }
        return games
    }
}
