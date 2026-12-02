# Darts

A darts scoring app for iPhone. One phone keeps the score for a group of 1 to 8 players. The app is made for daily games at an office dartboard.

All data stays on the phone. The app has no accounts, no network code, no analytics and no ads.

<p align="center">
  <img src="Darts/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="128" alt="App icon: a dartboard with a red bull and a dart">
</p>

## Features

- **Game modes**
  - **X01**: 101 to 901 or a custom start score. Straight, Double or Master In and Out. Legs and sets ("First to" or "Best of"). Checkout suggestions from 170 down.
  - **Cricket**: standard or cut-throat, with an optional round limit.
  - **Shanghai**: 1 to 20 rounds. A single, double and triple of the round's number in one visit wins at once.
  - **Klockan** (Around the Clock): Standard, Skip, Doubles only or Triples only, with an option to finish on the inner bull only.
- **Input dart by dart** on a fixed pad with DOUBLE and TRIPLE toggles, Miss and Bounce-out. Undo removes the last dart, also from an earlier player.
- **Play on for places**: with 3 or more players, the others can continue for 2nd place, 3rd place and so on.
- **History**: all games by day, with every leg and every visit. Resume a game in progress, or delete a game.
- **Players**: names, colours and emoji avatars. Archive a player to keep the statistics.
- **Backup**: export all data to one JSON file, and import it again (Merge or Replace all).
- **Old app stats**: import the X01 statistics of the previous app from a JSON file (`docs/LEGACY_STATS_FORMAT.md`). They combine with the new statistics as a baseline for each player.
- **Rules**: a "?" button on each setup screen explains the mode.
- **Statistics**: key numbers, comparison of players, average over time, segment distribution, visit combinations, leaderboards and head-to-head, with filters for game type, period and players.

## Design principles

- **The dart log is the only truth.** The app stores a game as its configuration, its players and the darts in sequence. The rules engine calculates the scores, the turn and the winner from a replay of the darts. Undo deletes the last dart and replays.
- **No lost data.** The app saves after each dart and each undo. A crash or a force quit loses nothing.
- **Fast with years of data.** A test with about 2 years of daily games (4,000 games, 291,000 darts) gives a replay of 1,000 darts in 0.05 ms and a statistics report in 0.02 s. Statistics and backups load in the background.
- **Versioned data model.** SwiftData uses a `VersionedSchema` and a migration plan from version 1.
- **Pure, tested rules.** All rules and calculations are in a Swift package without UI code, with unit tests.

## Project structure

| Path | Content |
|---|---|
| `Packages/DartsCore` | Local Swift package: segments, darts, one rules engine for each mode, checkout calculator, backup format and validation. No SwiftUI or SwiftData. |
| `Darts/` | The iOS app: SwiftUI views, view models and the SwiftData persistence. |
| `DartsTests/` | App tests: persistence, undo, play on and backup round trips. |
| `DartsUITests/` | UI smoke tests of the main flows. |
| `docs/SPEC.md` | The full specification. |
| `docs/BACKUP_FORMAT.md` | The backup file format. |
| `docs/LEGACY_STATS_FORMAT.md` | The file format for the statistics of the old app. |
| `CLAUDE.md` | Working rules and decisions for the AI coding assistant. |

## Requirements

- Xcode 27.2 or later (Swift 6)
- iOS 27.2 or later, iPhone only, portrait
- No third-party dependencies

## Build and test

If `xcode-select` points to the Command Line Tools, set `DEVELOPER_DIR` first:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
```

Run the rules tests (fast, no simulator):

```sh
cd Packages/DartsCore && swift test
```

Build the app and run all app tests in the simulator:

```sh
xcodebuild -project Darts.xcodeproj -scheme Darts \
  -destination 'platform=iOS Simulator,name=iPhone 17' test
```

The UI tests start the app with an in-memory store, so they do not change real data.

## Install on an iPhone with a free Apple ID

1. Open `Darts.xcodeproj` in Xcode.
2. Select your Personal Team under Signing & Capabilities.
3. Connect the iPhone and run the `Darts` scheme.
4. On the iPhone, trust the developer in Settings → General → VPN & Device Management.

A free account signs the app for 7 days. Run the app from Xcode again before it expires.

> **Caution:** The data survives a reinstall only if the bundle identifier stays the same. Do not change the bundle identifier, and export a backup before large changes.

## Status

| Phase | Content | Status |
|---|---|---|
| 0 | Project setup | Done |
| 1 | Core types, X01 engine, checkout table | Done |
| 2 | Playable X01: players, game screen, undo, resume | Done |
| 3 | History and backup | Done |
| 4 | Cricket, Shanghai, Klockan | Done |
| 5 | Statistics and charts | Done |
| 6 | Polish and performance | Done |

## License

No license is selected yet. Until a license is added, all rights are reserved.
