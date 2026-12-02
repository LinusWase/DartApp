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

extension TrebenConfig {
    /// For example "Treben · 3 lives".
    nonisolated var summary: String { "Treben · " + (lives == 1 ? "1 life" : "\(lives) lives") }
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
