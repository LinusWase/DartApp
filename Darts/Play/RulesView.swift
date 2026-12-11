import SwiftUI

/// The rules of a game mode, for the "?" button on the setup screen.
struct RulesView: View {
    let title: String
    let sections: [RuleSection]
    @Environment(\.dismiss) private var dismiss

    init(mode: GameMode) {
        title = "\(mode.title) Rules"
        sections = Self.sections(for: mode)
    }

    init(title: String, sections: [RuleSection]) {
        self.title = title
        self.sections = sections
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(sections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.rules, id: \.self) { rule in
                            Text(rule)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    struct RuleSection {
        let title: String
        let rules: [String]
    }

    /// The rules of a knockout tournament (`docs/SPEC.md` §6.6).
    static let tournament = RulesView(title: "Tournament Rules", sections: [
        RuleSection(title: "Knockout", rules: [
            "3 to 8 players play X01 games of 2 players. The winner of a game goes to the next round. The loser is out.",
            "The winner of the final wins the tournament.",
        ]),
        RuleSection(title: "Seeding and byes", rules: [
            "The order of the players is the seeding: the first player is seed 1. Random Order draws the seeding.",
            "The bracket has 4 places for 3 or 4 players and 8 places for 5 to 8 players. Seed 1 meets the lowest seed.",
            "A place without a player is a bye. The top seeds get the byes and go to the next round without a game.",
        ]),
        RuleSection(title: "Games", rules: [
            "All games use the same start score and in and out rules. Each round has its own number of legs.",
            "The higher seed throws first in each game. The first player then rotates each leg.",
            "The next game starts from the tournament screen. A game in progress can be resumed from the Play tab.",
            "A tournament has no handicap and no rematch.",
        ]),
    ])

    private static let common = RuleSection(title: "All modes", rules: [
        "Enter each dart on the pad. Tap DOUBLE or TRIPLE before the number. DOUBLE + 25 is the bull (50).",
        "0 is a miss (outside the scoring area). Bounce is a dart that hit the board but fell out. Both count as a thrown dart.",
        "Undo removes the last dart, also from an earlier player.",
        "With 3 or more players, the others can play on for 2nd place, 3rd place and so on after the winner.",
    ])

    private static let trainingCommon = RuleSection(title: "All trainings", rules: [
        "Enter each dart on the pad. Tap DOUBLE or TRIPLE before the number. DOUBLE + 25 is the bull (50).",
        "0 is a miss. Bounce is a dart that hit the board but fell out. Both count as a thrown dart.",
        "Undo removes the last dart.",
    ])

    static func sections(for mode: GameMode) -> [RuleSection] {
        let specific: [RuleSection] = switch mode {
        case .x01: [
            RuleSection(title: "Goal", rules: [
                "Each player starts at the start score (for example 501) and counts down to exactly 0.",
            ]),
            RuleSection(title: "In and out", rules: [
                "Double In: darts score only from the first double. Master In: from the first double or triple.",
                "Double Out: the last dart must be a double or the bull. Master Out: a double, a triple or the bull.",
            ]),
            RuleSection(title: "Bust", rules: [
                "If a dart takes the score below 0, the visit busts.",
                "With Double Out or Master Out, a visit also busts at 1 left, or at 0 with a wrong last dart.",
                "A bust ends the visit. The score goes back to the score at the start of the visit.",
            ]),
            RuleSection(title: "Legs and sets", rules: [
                "First to N: the first player to win N legs (or sets) wins. Best of N: the player who wins most of N.",
                "The first thrower moves to the next player each leg. Each set starts with the next player.",
                "During play on, the current leg continues without the winner. New legs start with the next remaining player.",
            ]),
        ]
        case .cricket: [
            RuleSection(title: "Goal", rules: [
                "Close 20, 19, 18, 17, 16, 15 and Bull, and have at least as many points as each opponent.",
            ]),
            RuleSection(title: "Marks", rules: [
                "A single gives 1 mark, a double 2 and a triple 3. The outer bull gives 1 mark and the bull 2.",
                "Three marks close a number. The board shows / for 1 mark, X for 2 and Ⓧ for closed.",
                "Other numbers give no marks.",
            ]),
            RuleSection(title: "Points", rules: [
                "Extra marks on a number that you closed give points (the number, Bull 25), while an opponent has the number open.",
                "When all players closed a number, it is dead and gives no points.",
                "Cut-throat: your extra marks give points to the opponents who have the number open. The lowest score wins.",
            ]),
            RuleSection(title: "Round limit", rules: [
                "At the round limit, the best score wins (cut-throat: the lowest). On equal points, the most marks on the board win (at most 3 for each number). Else it is a draw.",
            ]),
        ]
        case .shanghai: [
            RuleSection(title: "Goal", rules: [
                "Round 1 targets the 1, round 2 targets the 2, and so on. The highest total after the last round wins.",
            ]),
            RuleSection(title: "Points", rules: [
                "Only the number of the round scores: a single scores the number, a double 2 times, a triple 3 times.",
                "All other segments score 0.",
            ]),
            RuleSection(title: "Shanghai", rules: [
                "A single, a double and a triple of the round's number in one visit (any order) is a Shanghai. It wins at once (during play on: it takes the next place at once).",
                "Equal totals at the end share the place.",
            ]),
        ]
        case .colours: [
            RuleSection(title: "Goal", rules: [
                "Each round has a random colour: white, dark, green or red. All players throw at the same colour.",
                "The highest total after the last round wins. Equal totals share the place.",
            ]),
            RuleSection(title: "Points", rules: [
                "A dart on the colour of the round scores its number: a single the number, a double 2 times, a triple 3 times.",
                "All other darts score 0.",
            ]),
            RuleSection(title: "Colours on the board", rules: [
                "White: the singles of 1, 4, 6, 15, 17, 19, 16, 11, 9 and 5.",
                "Dark: the singles of 20, 18, 13, 10, 2, 3, 7, 8, 14 and 12.",
                "Green: the doubles and triples of the white numbers, and the outer bull (25).",
                "Red: the doubles and triples of the dark numbers, and the bull (50).",
            ]),
        ]
        case .klockan: [
            RuleSection(title: "Goal", rules: [
                "Hit 1, 2, 3 … up to 20 in sequence, then the bull to finish.",
                "After a hit, continue at the next number with the darts left of the visit.",
            ]),
            RuleSection(title: "Variants", rules: [
                "Standard: a single, double or triple of the number is one hit.",
                "Skip: a double moves 2 numbers on, a triple 3. You cannot skip past 20 to the bull.",
                "Doubles only / Triples only: only a double / triple of the number counts.",
            ]),
            RuleSection(title: "Bull", rules: [
                "The outer bull (25) and the bull (50) both finish, in all variants.",
                "With \"Finish on inner bull only\", only the bull (50) finishes.",
            ]),
            RuleSection(title: "Equal turns", rules: [
                "When a player finishes, the round continues so that all players have the same number of visits.",
                "All players who finish in that round share the place, listed by the darts they used.",
            ]),
        ]
        case .showdown: [
            RuleSection(title: "Goal", rules: [
                "Hit 1, 2, 3 … up to 20 in sequence, then the bull to finish. This is Around the Board (Klockan) with a twist.",
                "After a hit, continue at the next number with the darts left of the visit.",
            ]),
            RuleSection(title: "Twists", rules: [
                "Each round gets a random twist. The twist is the same for all players in that round.",
                "Standard: a single, double or triple of the number is one hit.",
                "Skip: a double moves 2 numbers on, a triple 3. You cannot skip past 20 to the bull.",
                "Doubles only / Triples only: only a double / triple of the number counts.",
                "The outer bull (25) and the bull (50) both finish, in all twists.",
            ]),
            RuleSection(title: "Equal turns", rules: [
                "When a player finishes, the round continues so that all players have the same number of visits.",
                "All players who finish in that round share the place, listed by the darts they used.",
            ]),
        ]
        case .checkoutClash: [
            RuleSection(title: "Goal", rules: [
                "Each round has one target, for example 81. All players throw one visit of 3 darts at the same target.",
                "The most points after the last round win. Equal points share the place.",
            ]),
            RuleSection(title: "Points", rules: [
                "The players with the lowest score left get 1 point. Equal scores share the point.",
                "A checkout (0 left) gets 1 bonus point: 2 points in all.",
                "If no player scores less than the target, nobody gets a point.",
            ]),
            RuleSection(title: "Double Out", rules: [
                "Finish on 0 with a double or the bull. The visit ends at the checkout.",
                "A bust (below 0, 1 left, or 0 without a double) ends the visit. The score goes back to the target.",
                "The panel shows a checkout route for the score left.",
            ]),
            RuleSection(title: "Targets", rules: [
                "Easy: 2 to 60. Normal: 61 to 100. Hard: 101 to 170.",
                "All targets can be finished with 3 darts. Start and Rematch draw new targets.",
            ]),
        ]
        case .cartographer: [
            RuleSection(title: "Goal", rules: [
                "Claim wedges of the board and connect neighbouring wedges. The wedges are the numbers 1 to 20 in board order: 20 is next to 1 and 5.",
                "2 players: the first player with 4 neighbouring wedges wins. 3 or more players: 3 neighbouring wedges.",
                "The game ends at once when a player has the chain.",
            ]),
            RuleSection(title: "Claim a wedge", rules: [
                "A dart in a free wedge gives you marks: a single 1, a double 2, a triple 3.",
                "With 2 marks, the wedge is yours. Each player has their own marks.",
                "A claimed wedge stays with its owner. Darts in it, the bull and misses do nothing.",
            ]),
            RuleSection(title: "Blocked board", rules: [
                "If no player can make the chain any more, the game ends.",
                "Then the longest chain wins, then the most wedges. Equal players share the place.",
                "The other places also go by the longest chain, then the most wedges.",
            ]),
        ]
        case .doubleOrNothing: [
            RuleSection(title: "Goal", rules: [
                "Get the highest total after the last round. Each round, each player throws one visit.",
            ]),
            RuleSection(title: "The Pot", rules: [
                "Dart 1 starts the pot with its points. A dart 1 with no points ends the visit.",
                "Before dart 2 and dart 3, tap Bank to end the visit and add the pot to your total. Or throw again.",
                "A dart after dart 1 that hits a double or the bull doubles the pot. Any other dart loses the pot: the round gives 0, and the visit ends.",
                "When dart 3 doubles the pot, the pot banks automatically.",
            ]),
            RuleSection(title: "End", rules: [
                "After the last round, the highest total wins. Equal totals share the place.",
                "Undo removes the bank first, then the darts.",
            ]),
        ]
        case .heist: [
            RuleSection(title: "Goal", rules: [
                "A team game. Open all locks of the vault before the alarm goes off. All players win or lose together.",
                "The players throw in turn, one visit each. Work together: the marks stay on the lock for the next player.",
            ]),
            RuleSection(title: "Locks", rules: [
                "Each lock is a random number from 1 to 20, or the bull. The vault shows all locks, so you can see the next one.",
                "A dart in the number of the current lock gives marks: a single 1, a double 2, a triple 3. The outer bull gives 1, the bull 2.",
                "3 marks open the lock. Extra marks are lost. Then the next lock starts.",
            ]),
            RuleSection(title: "Alarm", rules: [
                "Each dart without a mark on the current lock adds 1 to the alarm.",
                "When the alarm reaches its limit, the game ends and the team loses.",
            ]),
            RuleSection(title: "Statistics", rules: [
                "The Heist counts in your games, wins and darts. It does not count in head-to-head.",
            ]),
        ]
        case .treben: [
            RuleSection(title: "Goal", rules: [
                "Each player starts with 3 lives (you can choose 1 to 9). The last player with lives wins.",
                "Treben is also called Legs or Beat the Score in English.",
            ]),
            RuleSection(title: "Score to beat", rules: [
                "The first player throws 3 darts and sets the score. The first visit cannot lose a life.",
                "Each next player must score more than the visit just before, or lose a life.",
                "The score of a failed visit is the next score to beat all the same.",
                "With \"Equal is enough from 100\" (Swedish rules): when the score to beat is 100 or more, an equal score keeps the life.",
            ]),
            RuleSection(title: "Out", rules: [
                "A player with no lives left is out. The turn skips that player.",
                "The places after 1st go in the reverse order of the players who went out.",
            ]),
            RuleSection(title: "King of the Hill", rules: [
                "A variant without lives. A visit that beats the score wins 1 point, and the player takes the hill (the crown).",
                "A visit that does not beat the score wins nothing. Each visit is the next score to beat.",
                "The streak counts the visits in sequence that beat the score.",
                "When a player has the points to win, the round ends, so that all players have the same number of visits. The most points win. Equal points share the place.",
            ]),
        ]
        case .drill: [
            RuleSection(title: "Goal", rules: [
                "Throw the shown number of darts at each target, in sequence. The screen shows the target in large text.",
                "Daily Challenge: the date selects the challenge. All iPhones get the same challenge on the same day.",
                "Three-Dart Challenge: 30 random targets, 1 dart each.",
            ]),
            RuleSection(title: "Points", rules: [
                "A dart in the target segment scores 3 points. Example: the target is D16 and the dart hits D16.",
                "A dart in the target number but another ring scores 1 point. The outer bull and the bull are the same number.",
                "All other darts score 0.",
            ]),
            RuleSection(title: "Statistics", rules: [
                "Training darts count in the board and the accuracy of the player, not in games, wins or X01 statistics.",
            ]),
        ]
        case .checkoutTrainer: [
            RuleSection(title: "Goal", rules: [
                "Finish each number within the dart limit. The session has 10 numbers.",
            ]),
            RuleSection(title: "Rules", rules: [
                "X01 rules apply with the chosen out rule. A bust ends the visit, and the score goes back to the start of the visit.",
                "The attempt ends at the finish or when the dart limit is used. Then the next number starts.",
                "With a limit of 3 darts, the trainer gives only numbers that 3 darts can finish.",
            ]),
        ]
        case .scoringDrill: [
            RuleSection(title: "Goal", rules: [
                "Throw the chosen number of visits. Score a 3-dart average of at least the target.",
            ]),
            RuleSection(title: "Rules", rules: [
                "Each dart scores its face value. There is no bust and no out rule.",
                "The suggested target is your X01 average of the last 10 sessions + 5 %. You can change it.",
            ]),
        ]
        }
        return specific + (mode.isTraining ? [trainingCommon] : [common])
    }
}

#Preview {
    RulesView(mode: .klockan)
}
