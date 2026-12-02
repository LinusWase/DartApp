/// The area of the board that one dart hit.
///
/// `miss` is a dart outside the scoring area. `bounceOut` is a dart that hit
/// the board but fell out. Both score 0, count as a thrown dart and are never a hit.
/// `bull` (50) counts as a double in all modes.
public enum Segment: Hashable, Sendable {
    case miss
    case bounceOut
    case single(Int)
    case double(Int)
    case triple(Int)
    case outerBull
    case bull

    /// The face value of the dart: 0 for miss and bounce-out, 25 for outer bull, 50 for bull.
    public var score: Int {
        switch self {
        case .miss, .bounceOut: 0
        case .single(let n): n
        case .double(let n): 2 * n
        case .triple(let n): 3 * n
        case .outerBull: 25
        case .bull: 50
        }
    }

    /// The board number: 1...20, 25 for both bull segments, `nil` for miss and bounce-out.
    public var number: Int? {
        switch self {
        case .miss, .bounceOut: nil
        case .single(let n), .double(let n), .triple(let n): n
        case .outerBull, .bull: 25
        }
    }

    /// 0 for miss and bounce-out, 1 for single and outer bull, 2 for double and bull, 3 for triple.
    public var multiplier: Int {
        switch self {
        case .miss, .bounceOut: 0
        case .single, .outerBull: 1
        case .double, .bull: 2
        case .triple: 3
        }
    }

    /// True for a double and for the bull (50).
    public var isDouble: Bool { multiplier == 2 }

    /// True for a triple.
    public var isTriple: Bool { multiplier == 3 }

    /// True for all segments except miss and bounce-out.
    public var isHit: Bool { multiplier > 0 }

    /// False for a number outside 1...20.
    public var isValid: Bool {
        switch self {
        case .miss, .bounceOut, .outerBull, .bull: true
        case .single(let n), .double(let n), .triple(let n): (1...20).contains(n)
        }
    }

    /// The stable storage code: `M`, `BO`, `S1`...`S20`, `D1`...`D20`, `T1`...`T20`, `S25`, `D25`.
    ///
    /// Persistence and backups use this code. Do not change it.
    public var code: String {
        switch self {
        case .miss: "M"
        case .bounceOut: "BO"
        case .single(let n): "S\(n)"
        case .double(let n): "D\(n)"
        case .triple(let n): "T\(n)"
        case .outerBull: "S25"
        case .bull: "D25"
        }
    }

    /// Makes a segment from its storage code. Returns `nil` for an unknown or invalid code.
    public init?(code: String) {
        switch code {
        case "M": self = .miss
        case "BO": self = .bounceOut
        case "S25": self = .outerBull
        case "D25": self = .bull
        default:
            guard let prefix = code.first, let n = Int(code.dropFirst()), (1...20).contains(n) else { return nil }
            switch prefix {
            case "S": self = .single(n)
            case "D": self = .double(n)
            case "T": self = .triple(n)
            default: return nil
            }
        }
    }

    /// A short label for display: `0` (miss), `B` (bounce-out), `20`, `D20`, `T20`, `25`, `Bull`.
    public var label: String {
        switch self {
        case .miss: "0"
        case .bounceOut: "B"
        case .single(let n): "\(n)"
        case .double(let n): "D\(n)"
        case .triple(let n): "T\(n)"
        case .outerBull: "25"
        case .bull: "Bull"
        }
    }

    /// All 62 segments that score: singles, doubles and triples of 1...20, outer bull and bull.
    public static let allScoring: [Segment] =
        (1...20).map { .single($0) } + (1...20).map { .double($0) } + (1...20).map { .triple($0) } + [.outerBull, .bull]

    /// All 64 segments, including miss and bounce-out.
    public static let all: [Segment] = [.miss, .bounceOut] + allScoring
}

extension Segment: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let code = try container.decode(String.self)
        guard let segment = Segment(code: code) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown segment code '\(code)'")
        }
        self = segment
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(code)
    }
}

extension Segment: CustomStringConvertible {
    public var description: String { label }
}
