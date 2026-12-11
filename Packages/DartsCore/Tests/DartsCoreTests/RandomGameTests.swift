import Foundation
import Testing
@testable import DartsCore

/// The Random mode: a mode with equal chances, and its configuration for the difficulty.
@Suite struct RandomGameTests {
    @Test func configurationsForEachDifficulty() {
        #expect(RandomGame.game(modeID: "x01", difficulty: .easy) == .x01(X01Config(startScore: 301, outRule: .straight)))
        #expect(RandomGame.game(modeID: "x01", difficulty: .normal) == .x01(X01Config(startScore: 501, outRule: .double)))
        #expect(RandomGame.game(modeID: "x01", difficulty: .hard)
                == .x01(X01Config(startScore: 501, inRule: .double, outRule: .double)))
        #expect(RandomGame.game(modeID: "cricket", difficulty: .normal) == .cricket(CricketConfig()))
        #expect(RandomGame.game(modeID: "cricket", difficulty: .hard) == .cricket(CricketConfig(cutThroat: true)))
        #expect(RandomGame.game(modeID: "shanghai", difficulty: .easy) == .shanghai(ShanghaiConfig(rounds: 7)))
        #expect(RandomGame.game(modeID: "shanghai", difficulty: .hard) == .shanghai(ShanghaiConfig(rounds: 20)))
        #expect(RandomGame.game(modeID: "klockan", difficulty: .easy) == .klockan(KlockanConfig(variant: .skip)))
        #expect(RandomGame.game(modeID: "klockan", difficulty: .hard) == .klockan(KlockanConfig(variant: .doublesOnly)))
        #expect(RandomGame.game(modeID: "treben", difficulty: .hard) == .treben(TrebenConfig()))
        #expect(RandomGame.game(modeID: "colours", difficulty: .easy, seed: 3)
                == .colours(ColoursConfig(rounds: 5, seed: 3)))
        #expect(RandomGame.game(modeID: "showdown", difficulty: .hard, seed: 5) == .showdown(ShowdownConfig(seed: 5)))
        #expect(RandomGame.game(modeID: "checkoutClash", difficulty: .hard, seed: 6)
                == .checkoutClash(CheckoutClashConfig(rounds: 5, level: .hard, seed: 6)))
        #expect(RandomGame.game(modeID: "cartographer", difficulty: .easy) == .cartographer(CartographerConfig()))
        #expect(RandomGame.game(modeID: "heist", difficulty: .hard, seed: 2) == .heist(HeistConfig(locks: 7, alarm: 20, seed: 2)))
        #expect(RandomGame.game(modeID: "doubleOrNothing", difficulty: .easy) == .doubleOrNothing(DoubleOrNothingConfig(rounds: 3)))
        #expect(RandomGame.game(modeID: "drill", difficulty: .easy) == nil, "No training modes")
    }

    @Test func allConfigurationsAreValid() {
        for modeID in RandomGame.modeIDs {
            for difficulty in RandomDifficulty.allCases {
                let game = RandomGame.game(modeID: modeID, difficulty: difficulty)
                #expect(game?.modeID == modeID)
                let valid: Bool? = switch game {
                case .x01(let c): c.isValid
                case .cricket(let c): c.isValid
                case .shanghai(let c): c.isValid
                case .klockan(let c): c.isValid
                case .treben(let c): c.isValid
                case .colours(let c): c.isValid
                case .showdown(let c): c.isValid
                case .checkoutClash(let c): c.isValid
                case .cartographer(let c): c.isValid
                case .heist(let c): c.isValid
                case .doubleOrNothing(let c): c.isValid
                case nil: nil
                }
                #expect(valid == true, "\(modeID) \(difficulty)")
            }
        }
    }

    @Test func oneOrMorePlayers() {
        #expect(!RandomGame.modeIDs(playerCount: 1).contains("treben"))
        #expect(!RandomGame.modeIDs(playerCount: 1).contains("checkoutClash"))
        #expect(!RandomGame.modeIDs(playerCount: 1).contains("cartographer"))
        #expect(RandomGame.modeIDs(playerCount: 1).count == RandomGame.modeIDs.count - 3)
        #expect(RandomGame.modeIDs(playerCount: 2) == RandomGame.modeIDs)
        var random = SeededRandom(seed: 1)
        for _ in 0..<200 {
            let modeID = RandomGame.draw(difficulty: .normal, playerCount: 1, using: &random)?.modeID
            #expect(modeID != "treben" && modeID != "checkoutClash" && modeID != "cartographer")
        }
    }

    @Test func drawAgainChangesTheMode() {
        var random = SeededRandom(seed: 4)
        for modeID in RandomGame.modeIDs {
            for _ in 0..<30 {
                #expect(RandomGame.draw(difficulty: .easy, playerCount: 3, excluding: modeID, using: &random)?.modeID != modeID)
            }
        }
    }

    @Test func drawsEveryMode() {
        var random = SeededRandom(seed: 9)
        let drawn = Set((0..<300).compactMap { _ in RandomGame.draw(difficulty: .hard, playerCount: 2, using: &random)?.modeID })
        #expect(drawn == Set(RandomGame.modeIDs))
    }
}
