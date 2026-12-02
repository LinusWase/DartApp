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

/// The throw tendencies of one simulated player. The test data shows that each statistic finds
/// the tendency (`docs/expansion/PLAN.md` §2.4).
public struct SamplePlayerProfile: Hashable, Sendable {
    /// The base skill, 0...1.
    public var skill: Double
    /// The number that the player aims at to score (as a triple).
    public var scoringNumber: Int
    /// When a dart misses its number and lands on a neighbour: the part (0...1) that goes to the right
    /// neighbour (clockwise; for 20 that is 1). The rest goes to the left neighbour.
    public var rightDrift: Double
    /// A factor on the hit chance of single doubles, for example `[16: 1.8]` for a strong D16.
    public var doubleFactors: [Int: Double]
    /// The change of the skill from visit to visit: each visit gets a skill in skill ± streakiness.
    public var streakiness: Double

    public init(skill: Double, scoringNumber: Int = 20, rightDrift: Double = 0.5, doubleFactors: [Int: Double] = [:],
                streakiness: Double = 0) {
        self.skill = skill
        self.scoringNumber = scoringNumber
        self.rightDrift = rightDrift
        self.doubleFactors = doubleFactors
        self.streakiness = streakiness
    }

    /// The four sample players of the debug data, in the order Anna, Erik, Sara, Johan (made-up names):
    /// - Anna aims at T20 and drifts to 1 (right) much more than to 5; she is streaky.
    /// - Erik is strong on D16.
    /// - Sara aims at T19 and is weak on D10.
    /// - Johan is a steady scorer.
    public static let personas: [SamplePlayerProfile] = [
        SamplePlayerProfile(skill: 0.55, rightDrift: 0.85, streakiness: 0.3),
        SamplePlayerProfile(skill: 0.5, doubleFactors: [16: 1.9]),
        SamplePlayerProfile(skill: 0.5, scoringNumber: 19, doubleFactors: [10: 0.25]),
        SamplePlayerProfile(skill: 0.6, streakiness: 0),
    ]
}

/// Generates realistic games for previews and performance tests. Each simulated player aims like
/// a pub player (checkout routes, the scoring triple, open Cricket numbers) and hits by skill. Not for real data.
public enum SampleGames {
    /// The numbers around the board, clockwise from 20.
    static let board = DartboardLayout.order

    /// The result of a throw at `aim` by a player with `skill` (0...1).
    static func throwDart(at aim: Segment, skill: Double, rng: inout SeededRandom) -> Segment {
        throwDart(at: aim, skill: skill, profile: nil, rng: &rng)
    }

    /// The result of a throw at `aim`. `profile` adds the double factors and the drift of a player.
    static func throwDart(at aim: Segment, skill: Double, profile: SamplePlayerProfile?,
                          rng: inout SeededRandom) -> Segment {
        let roll = Double.random(in: 0..<1, using: &rng)
        if roll < 0.015 { return .bounceOut }
        if roll < 0.03 + (1 - skill) * 0.04 { return .miss }
        var hitChance: Double = switch aim {
        case .triple: 0.12 + skill * 0.33
        case .double: 0.15 + skill * 0.35
        case .bull: 0.06 + skill * 0.2
        case .outerBull: 0.2 + skill * 0.3
        default: 0.75 + skill * 0.2
        }
        if case .double(let n) = aim, let factor = profile?.doubleFactors[n] { hitChance = min(0.95, hitChance * factor) }
        if Double.random(in: 0..<1, using: &rng) < hitChance { return aim }
        // Missed the aimed segment: mostly the single of the number, else a neighbour.
        guard let number = aim.number else { return .miss }
        if number == 25 {
            return Double.random(in: 0..<1, using: &rng) < 0.4 ? .outerBull : .single(board.randomElement(using: &rng)!)
        }
        if Double.random(in: 0..<1, using: &rng) < 0.6 { return .single(number) }
        let right: Bool
        if let profile {
            right = Double.random(in: 0..<1, using: &rng) < profile.rightDrift
        } else {
            right = Bool.random(using: &rng)
        }
        let neighbour = right ? DartboardLayout.rightNeighbour(of: number) : DartboardLayout.leftNeighbour(of: number)
        return Double.random(in: 0..<1, using: &rng) < 0.85 ? .single(neighbour)
            : (Bool.random(using: &rng) ? .triple(neighbour) : .double(neighbour))
    }

    /// Plays one game until 1st place (and sometimes further) and returns its darts.
    static func play<G: DartGame>(_ type: G.Type, config: G.Config, skills: [Double], playOn: Bool,
                                  profiles: [SamplePlayerProfile]? = nil,
                                  rng: inout SeededRandom, aim: (G, Int) -> Segment) -> [Segment]? {
        var state = G(config: config, playerCount: skills.count)
        var darts: [Segment] = []
        var visitSkill = skills
        while !state.isOver, darts.count < 4000 {
            if state.isFinished, !playOn { break }
            let p = state.currentPlayerIndex
            let profile = profiles?[p]
            if let profile, state.currentVisit.count == 0, profile.streakiness > 0 {
                let change = Double.random(in: -profile.streakiness...profile.streakiness, using: &rng)
                visitSkill[p] = min(1, max(0, skills[p] + change))
            }
            let segment = throwDart(at: aim(state, p), skill: visitSkill[p], profile: profile, rng: &rng)
            guard state.play(segment) != nil else { return nil }
            darts.append(segment)
        }
        return state.isFinished ? darts : nil
    }

    static func aimX01(_ state: X01State, _ p: Int) -> Segment { aimX01(state, p, scoringNumber: 20) }

    static func aimX01(_ state: X01State, _ p: Int, scoringNumber: Int) -> Segment {
        if let route = state.checkoutRoute(forPlayer: p), let first = route.first { return first }
        let remaining = state.players[p].remaining
        if !state.players[p].hasOpened { return .double(20) }
        if remaining <= 60 { return .single(min(20, max(1, remaining - 32))) }
        return .triple(scoringNumber)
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
    ///
    /// `profiles` gives the tendencies of the first players (for example `SamplePlayerProfile.personas`).
    /// The other players get a random skill and no tendencies.
    public static func generate(days: Int, gamesPerDay: Int, playerCount: Int = 8, start: Date,
                                seed: UInt64 = 1, profiles: [SamplePlayerProfile] = []) -> [SampleGame] {
        var rng = SeededRandom(seed: seed)
        let randomSkills = (0..<playerCount).map { _ in Double.random(in: 0.25...0.8, using: &rng) }
        let allProfiles = (0..<playerCount).map { i in
            i < profiles.count ? profiles[i] : SamplePlayerProfile(skill: randomSkills[i])
        }
        let skills = allProfiles.map(\.skill)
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
                // Without profiles, the old generator: the throws do not use a profile.
                let gameProfiles: [SamplePlayerProfile]? = profiles.isEmpty ? nil : players.map { allProfiles[$0] }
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
                    darts = play(X01State.self, config: x01, skills: playerSkills, playOn: playOn, profiles: gameProfiles,
                                 rng: &rng) { state, p in
                        aimX01(state, p, scoringNumber: gameProfiles?[p].scoringNumber ?? 20)
                    }
                case 75..<85:
                    let cricket = CricketConfig(cutThroat: kind == 84)
                    config = try! encoder.encode(cricket)
                    modeID = CricketState.modeID
                    darts = play(CricketState.self, config: cricket, skills: playerSkills, playOn: playOn,
                                 profiles: gameProfiles, rng: &rng, aim: aimCricket)
                case 85..<93:
                    let shanghai = ShanghaiConfig(rounds: 7)
                    config = try! encoder.encode(shanghai)
                    modeID = ShanghaiState.modeID
                    darts = play(ShanghaiState.self, config: shanghai, skills: playerSkills, playOn: playOn,
                                 profiles: gameProfiles, rng: &rng) { state, _ in
                        .triple(state.target)
                    }
                case 93..<97:
                    let klockan = KlockanConfig(variant: kind == 96 ? .skip : .standard)
                    config = try! encoder.encode(klockan)
                    modeID = KlockanState.modeID
                    darts = play(KlockanState.self, config: klockan, skills: playerSkills, playOn: playOn,
                                 profiles: gameProfiles, rng: &rng, aim: aimKlockan)
                default:
                    let treben = TrebenConfig()
                    config = try! encoder.encode(treben)
                    modeID = TrebenState.modeID
                    darts = play(TrebenState.self, config: treben, skills: playerSkills, playOn: playOn,
                                 profiles: gameProfiles, rng: &rng) { _, p in
                        .triple(gameProfiles?[p].scoringNumber ?? 20)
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
