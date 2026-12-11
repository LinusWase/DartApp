import DartsCore
import SwiftUI

extension Binding where Value == Bool {
    /// A binding that is true while `optional` has a value. Setting false clears the value.
    init<T>(presenting optional: Binding<T?>) {
        self.init(get: { optional.wrappedValue != nil },
                  set: { if !$0 { optional.wrappedValue = nil } })
    }
}

extension X01Config {
    /// A short summary, for example "501 · Double Out · First to 3 legs".
    nonisolated var summary: String {
        var parts = ["\(startScore)"]
        if inRule != .straight { parts.append(inRule.title + " In") }
        parts.append(outRule.title + " Out")
        if let sets = format.sets { parts.append(sets.summary(unit: "set")) }
        parts.append(format.legs.summary(unit: "leg"))
        if hasHandicap { parts.append("Handicap") }
        return parts.joined(separator: " · ")
    }
}

extension CricketConfig {
    /// For example "Cricket · Cut-throat · 20 rounds".
    nonisolated var summary: String {
        var parts = ["Cricket"]
        if cutThroat { parts.append("Cut-throat") }
        parts.append(roundLimit.map { "\($0) rounds" } ?? "No round limit")
        return parts.joined(separator: " · ")
    }
}

extension ShanghaiConfig {
    nonisolated var summary: String { "Shanghai · \(rounds) rounds" }
}

extension ColoursConfig {
    nonisolated var summary: String { "Colours · " + (rounds == 1 ? "1 round" : "\(rounds) rounds") }
}

extension ShowdownConfig {
    nonisolated var summary: String { "Showdown · Around the Board" }
}

extension CheckoutClashConfig {
    /// For example "Checkout Clash · Normal · 5 rounds".
    nonisolated var summary: String {
        "Checkout Clash · \(level.title) · " + (rounds == 1 ? "1 round" : "\(rounds) rounds")
    }
}

extension DrillConfig {
    /// For example "Daily Challenge · Doubles Tour", "Target Practice · D16" or "Three-Dart Challenge · Hard".
    nonisolated var summary: String {
        switch kind {
        case .daily:
            "Daily Challenge · " + (challengeID.flatMap(DailyChallenge.challenge(id:))?.title ?? "Drill")
        case .targetPractice:
            "Target Practice · " + (Set(targets).count == 1 ? targets[0].label : "\(targets.count) targets")
        case .threeDart:
            "Three-Dart Challenge · " + (difficulty?.title ?? "")
        }
    }
}

extension CheckoutTrainerConfig {
    /// For example "Checkout Trainer · Medium · 9 darts".
    nonisolated var summary: String {
        var parts = ["Checkout Trainer", difficulty?.title ?? "Weakest range", "\(dartLimit) darts"]
        if outRule != .double { parts.append(outRule.title + " Out") }
        return parts.joined(separator: " · ")
    }
}

extension ScoringDrillConfig {
    /// For example "Beat Your Average · 10 visits · target 55.4".
    nonisolated var summary: String {
        "Beat Your Average · \(visits) visits · target " + targetAverage.formatted(.number.precision(.fractionLength(1)))
    }
}

extension TrainingDifficulty {
    nonisolated var title: String {
        switch self {
        case .easy: "Easy"
        case .medium: "Medium"
        case .hard: "Hard"
        }
    }
}

extension TrebenConfig {
    /// For example "Treben · 3 lives" or "King of the Hill · 5 points".
    nonisolated var summary: String {
        switch variant {
        case .lives: "Treben · " + (lives == 1 ? "1 life" : "\(lives) lives")
        case .kingOfTheHill: "King of the Hill · " + (pointsToWin == 1 ? "1 point" : "\(pointsToWin) points")
        }
    }
}

extension KlockanConfig.Variant {
    nonisolated var title: String {
        switch self {
        case .standard: "Standard"
        case .skip: "Skip"
        case .doublesOnly: "Doubles only"
        case .triplesOnly: "Triples only"
        }
    }

    nonisolated var detail: String {
        switch self {
        case .standard: "Single, double and triple each count as one hit."
        case .skip: "A double skips 2 targets, a triple 3. You cannot skip past 20 to Bull."
        case .doublesOnly: "Only doubles of the target count."
        case .triplesOnly: "Only triples of the target count."
        }
    }
}

extension KlockanConfig {
    nonisolated var summary: String {
        var parts = ["Klockan"]
        if variant != .standard { parts.append(variant.title) }
        if innerBullOnly { parts.append("Inner bull") }
        return parts.joined(separator: " · ")
    }
}

extension InRule {
    nonisolated var title: String {
        switch self {
        case .straight: "Straight"
        case .double: "Double"
        case .master: "Master"
        }
    }
}

extension OutRule {
    nonisolated var title: String {
        switch self {
        case .straight: "Straight"
        case .double: "Double"
        case .master: "Master"
        }
    }
}

extension MatchTarget {
    nonisolated func summary(unit: String) -> String {
        let plural = count == 1 ? unit : unit + "s"
        switch kind {
        case .firstTo: return "First to \(count) \(plural)"
        case .bestOf: return "Best of \(count) \(plural)"
        }
    }
}

extension Segment {
    /// The name for VoiceOver, for example "Triple 20".
    nonisolated var spokenName: String {
        switch self {
        case .miss: "Miss"
        case .bounceOut: "Bounce-out"
        case .single(let n): "\(n)"
        case .double(let n): "Double \(n)"
        case .triple(let n): "Triple \(n)"
        case .outerBull: "Outer bull"
        case .bull: "Bull"
        }
    }
}

extension Array where Element == Segment {
    /// A route as text, for example "T20 T20 Bull".
    nonisolated var routeText: String { map(\.label).joined(separator: " ") }
}
