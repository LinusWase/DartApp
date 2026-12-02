import Foundation

/// The layout of a standard dartboard: the order of the numbers and the ring sizes.
///
/// The numbers go clockwise from the top: 20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5.
/// Seen by the player, the clockwise neighbour is on the right (1 is right of 20, 5 is left of 20).
public enum DartboardLayout {
    /// The numbers clockwise from the top.
    public static let order = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]

    /// The position of each number in `order` (index 1...20).
    private static let positions: [Int] = {
        var result = [Int](repeating: 0, count: 21)
        for (i, n) in order.enumerated() { result[n] = i }
        return result
    }()

    /// The position of a number (1...20) in clockwise order from the top (0...19).
    public static func position(of number: Int) -> Int {
        precondition((1...20).contains(number), "The number is 1...20")
        return positions[number]
    }

    /// The neighbour on the right of the player (clockwise).
    public static func rightNeighbour(of number: Int) -> Int { order[(position(of: number) + 1) % 20] }

    /// The neighbour on the left of the player (anticlockwise).
    public static func leftNeighbour(of number: Int) -> Int { order[(position(of: number) + 19) % 20] }

    /// The angle of the centre of a number's sector, in degrees clockwise from the top (20 is 0°, 1 is 18°).
    public static func centreAngle(of number: Int) -> Double { Double(position(of: number)) * 18 }

    /// The width of one sector in degrees.
    public static let sectorAngle = 18.0

    /// The number at an angle in degrees clockwise from the top. The angle can be any value.
    public static func number(atAngle degrees: Double) -> Int {
        let normalized = (degrees + sectorAngle / 2).truncatingRemainder(dividingBy: 360)
        let positive = normalized < 0 ? normalized + 360 : normalized
        return order[Int(positive / sectorAngle) % 20]
    }

    // MARK: - Rings

    /// Ring radii as a fraction of the outer edge of the double ring (standard board, 170 mm).
    public enum Radius {
        public static let bull = 6.35 / 170
        public static let outerBull = 15.9 / 170
        public static let tripleInner = 99.0 / 170
        public static let tripleOuter = 107.0 / 170
        public static let doubleInner = 162.0 / 170
        public static let doubleOuter = 1.0
    }

    /// The segment at a point, given as the distance from the centre (fraction of the double ring's
    /// outer edge) and the angle in degrees clockwise from the top. Outside the double ring: `miss`.
    public static func segment(radius: Double, angle: Double) -> Segment {
        if radius <= Radius.bull { return .bull }
        if radius <= Radius.outerBull { return .outerBull }
        if radius > Radius.doubleOuter { return .miss }
        let n = number(atAngle: angle)
        if radius >= Radius.doubleInner { return .double(n) }
        if radius >= Radius.tripleInner && radius <= Radius.tripleOuter { return .triple(n) }
        return .single(n)
    }
}
