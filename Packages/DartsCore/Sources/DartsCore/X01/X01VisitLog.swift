/// One visit of an X01 game, for the history of a game.
public struct X01VisitRecord: Hashable, Sendable {
    public var setIndex: Int
    public var legIndex: Int
    /// The round in the leg, starting at 0.
    public var visitIndex: Int
    public var playerIndex: Int
    /// The darts, the points under the rules, and the bust flag.
    public var visit: Visit
    /// The remaining score of the player after the visit. 0 after a checkout.
    public var remainingAfter: Int
    /// True if the visit won the leg.
    public var isCheckout: Bool
    /// False for the last visit of a game in progress that has fewer than 3 darts and did not end.
    public var isComplete: Bool
}

extension X01Engine {
    /// All visits of a game in throw order, from the dart log.
    public static func visitLog(config: X01Config, playerCount: Int, darts: some Sequence<Segment>) -> [X01VisitRecord] {
        var state = X01State(config: config, playerCount: playerCount)
        var records: [X01VisitRecord] = []
        var current: X01VisitRecord?
        for segment in darts {
            guard let outcome = state.apply(segment) else { break }
            let position = outcome.position
            if position.dartInVisit == 0 || current == nil {
                current = X01VisitRecord(setIndex: position.setIndex, legIndex: position.legIndex,
                                         visitIndex: position.visitIndex, playerIndex: position.playerIndex,
                                         visit: Visit(), remainingAfter: 0, isCheckout: false, isComplete: false)
            }
            current!.visit.append(segment)
            current!.visit.points += outcome.points
            let checkout = [X01DartEvent.legWon, .setWon, .matchWon, .placed].contains(outcome.event)
            if outcome.event == .bust {
                current!.visit.isBust = true
                current!.visit.points = 0
            }
            let ended = checkout || outcome.event == .bust || current!.visit.isComplete
            current!.isCheckout = checkout
            current!.remainingAfter = checkout ? 0 : state.players[position.playerIndex].remaining
            if ended {
                current!.isComplete = true
                records.append(current!)
                current = nil
            }
        }
        if let current { records.append(current) }
        return records
    }
}
