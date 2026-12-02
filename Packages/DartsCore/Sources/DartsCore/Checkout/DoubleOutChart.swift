/// The curated Double Out checkout chart for a visit with 3 darts left (2...170).
///
/// Each route uses the fewest darts possible. The chart prefers the finishing doubles
/// D20, D16, D8, D18, D12 and Bull, and the routes that professional players use.
/// The bogey numbers 159, 162, 163, 165, 166, 168 and 169 have no entry.
/// Format: one entry for each line, `<score>: <segment codes>`. See `Segment.code`.
enum DoubleOutChart {
    static let source = """
    2: D1
    3: S1 D1
    4: D2
    5: S1 D2
    6: D3
    7: S3 D2
    8: D4
    9: S1 D4
    10: D5
    11: S3 D4
    12: D6
    13: S5 D4
    14: D7
    15: S7 D4
    16: D8
    17: S1 D8
    18: D9
    19: S3 D8
    20: D10
    21: S5 D8
    22: D11
    23: S7 D8
    24: D12
    25: S9 D8
    26: D13
    27: S11 D8
    28: D14
    29: S13 D8
    30: D15
    31: S15 D8
    32: D16
    33: S1 D16
    34: D17
    35: S3 D16
    36: D18
    37: S5 D16
    38: D19
    39: S7 D16
    40: D20
    41: S9 D16
    42: S10 D16
    43: S3 D20
    44: S4 D20
    45: S13 D16
    46: S6 D20
    47: S15 D16
    48: S16 D16
    49: S17 D16
    50: D25
    51: S11 D20
    52: S12 D20
    53: S13 D20
    54: S14 D20
    55: S15 D20
    56: S16 D20
    57: S17 D20
    58: S18 D20
    59: S19 D20
    60: S20 D20
    61: T15 D8
    62: T10 D16
    63: T13 D12
    64: T16 D8
    65: S25 D20
    66: T10 D18
    67: T17 D8
    68: T20 D4
    69: T19 D6
    70: T18 D8
    71: T13 D16
    72: T16 D12
    73: T19 D8
    74: T14 D16
    75: T17 D12
    76: T20 D8
    77: T19 D10
    78: T18 D12
    79: T19 D11
    80: T20 D10
    81: T19 D12
    82: T14 D20
    83: T17 D16
    84: T20 D12
    85: T15 D20
    86: T18 D16
    87: T17 D18
    88: T16 D20
    89: T19 D16
    90: T20 D15
    91: T17 D20
    92: T20 D16
    93: T19 D18
    94: T18 D20
    95: T19 D19
    96: T20 D18
    97: T19 D20
    98: T20 D19
    99: T19 S10 D16
    100: T20 D20
    101: T17 D25
    102: T20 S10 D16
    103: T20 S3 D20
    104: T18 D25
    105: T20 S13 D16
    106: T20 S14 D16
    107: T19 D25
    108: T20 S16 D16
    109: T20 S17 D16
    110: T20 D25
    111: T20 S19 D16
    112: T20 S12 D20
    113: T20 S13 D20
    114: T20 S14 D20
    115: T20 S15 D20
    116: T20 S16 D20
    117: T20 S17 D20
    118: T20 S18 D20
    119: T19 T10 D16
    120: T20 S20 D20
    121: T17 T10 D20
    122: T18 T20 D4
    123: T19 T16 D9
    124: T20 T16 D8
    125: S25 T20 D20
    126: T19 T19 D6
    127: T20 T17 D8
    128: T18 T14 D16
    129: T19 T16 D12
    130: T20 T18 D8
    131: T20 T13 D16
    132: T20 T16 D12
    133: T20 T19 D8
    134: T20 T14 D16
    135: T20 T17 D12
    136: T20 T20 D8
    137: T20 T19 D10
    138: T20 T18 D12
    139: T20 T13 D20
    140: T20 T20 D10
    141: T20 T19 D12
    142: T20 T14 D20
    143: T20 T17 D16
    144: T20 T20 D12
    145: T20 T15 D20
    146: T20 T18 D16
    147: T20 T17 D18
    148: T20 T16 D20
    149: T20 T19 D16
    150: T20 T18 D18
    151: T20 T17 D20
    152: T20 T20 D16
    153: T20 T19 D18
    154: T20 T18 D20
    155: T20 T19 D19
    156: T20 T20 D18
    157: T20 T19 D20
    158: T20 T20 D19
    160: T20 T20 D20
    161: T20 T17 D25
    164: T20 T18 D25
    167: T20 T19 D25
    170: T20 T20 D25
    """

    /// Routes for a visit with exactly 3 darts left that use one dart more than the minimum.
    /// The setup dart keeps two darts at a double, which is a larger target than the bull.
    /// With 2 darts left, the minimum route from `routes` applies (for example 101 = T17 Bull).
    static let threeDartSetups: [Int: [Segment]] = [
        50: [.single(10), .double(20)],
        101: [.triple(20), .single(1), .double(20)],
    ]

    /// The parsed chart, indexed by remaining score (0...170). `nil` where no route exists.
    static let routes: [[Segment]?] = {
        var table = [[Segment]?](repeating: nil, count: 171)
        for line in source.split(separator: "\n") {
            let parts = line.split(separator: ":")
            guard parts.count == 2, let score = Int(parts[0].filter { !$0.isWhitespace }) else {
                preconditionFailure("Bad chart line: \(line)")
            }
            table[score] = parts[1].split(separator: " ").map { code in
                guard let segment = Segment(code: String(code)) else { preconditionFailure("Bad code in: \(line)") }
                return segment
            }
        }
        return table
    }()
}
