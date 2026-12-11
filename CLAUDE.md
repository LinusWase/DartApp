# Darts Scorer – agent guide

Personal iOS darts scoring app for one iPhone. The full specification is in `docs/SPEC.md`. The specification is the source of truth. If this file and the specification disagree, the specification wins. Update this file when a decision changes.

## Non-negotiables

1. Never change the bundle identifier (`com.linuswase.Darts`). Data survives a reinstall only with the same bundle identifier.
2. Never change SwiftData models without a new `VersionedSchema` and a migration stage in the `SchemaMigrationPlan`. The current version is `SchemaV6`; `SchemaV1` to `SchemaV5` stay frozen. Move the type aliases to the new version.
3. Game rules and statistics live in `DartsCore` and have tests. `swift test` must pass before each commit and each phase handover.
4. The app must build without warnings for the iOS Simulator.
5. No third-party dependencies. No network code.
6. No capabilities that a free Personal Team cannot sign (iCloud, Push, App Groups, Sign in with Apple, HealthKit, extensions).

## Git

The repository has the remote `origin` on the owner's public GitHub. These rules replace the git steps in `docs/SPEC.md` §12.

- Commit after each completed step (a feature, a fix, or a phase item). Run `swift test` and the simulator build first. Commit only when both pass. Also run the other tests that "Build and test" lists for each change. The full UI suite is not necessary for each commit.
- Push to `origin` only when the owner asks for it in the session.
- Never commit secrets or personal data. Examples: signing certificates and profiles, `.env` files, backup files (`darts-backup-*.json`, they contain player names), real names of colleagues in sample data, and Xcode file headers with a name or an employer. Use made-up names (Anna, Erik, Sara) in previews and tests.
- Before each commit, examine `git status` and the staged diff. Stage files by name. Do not use `git add -A` or `git add .`.
- Never change git config, the user identity (`user.name`, `user.email`) or the remotes.
- Never rewrite published history: no force push, no rebase or amend of pushed commits.
- Commit messages: a short subject in the imperative mood, no period, no ticket ID. Then an empty line, a short "why" if it helps, and a list of the changes. End with the `Co-Authored-By` trailer.

## Project decisions (differ from or add to the specification)

- Deployment target: iOS 27.2 (the owner's phone runs 27.2.1). The `DartsCore` package declares iOS 18 / macOS 15 so that `swift test` runs on the Mac.
- Xcode 27.2, Swift 6.4.2, Swift 6 language mode. iPhone only, portrait only.
- The Xcode project uses the JSON project format (`Darts.xcodeproj/project.xcproj`). After a manual edit, run `xcprojformatter Darts.xcodeproj` to check the file. The local package link is in the top-level `"packages"` key and in `"package-product-members"` of the `Darts` target.
- The app target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`. `DartsCore` uses the default (nonisolated). Keep `DartsCore` types `Sendable`.
- X01 set rotation is PDC style: set `s` starts with player `s mod n`, leg `l` of a set starts with `(s + l) mod n`.
- "Best of N" permits only odd N. It means "first to N / 2 + 1".
- A bust reverts the whole visit, also an opening (Double In / Master In) in that visit.
- Checkout: Double Out uses the curated chart in `DoubleOutChart.swift`. Straight Out and Master Out use a cost search in `CheckoutCalculator.swift`. Before a player opens, the app shows a route only if its first dart opens.
- `Segment.code` (`M`, `BO`, `S1`…`T20`, `S25`, `D25`) is the storage format. Never change it.
- `DartsCore` identifies players by their index in the player order. The app maps indexes to player UUIDs.
- `DartPosition.legIndex` counts inside the set. `visitIndex` is the round inside the leg.
- Double Out with exactly 3 darts left: 50 = `10 D20` and 101 = `T20 1 D20` (`DoubleOutChart.threeDartSetups`). With 2 darts left: Bull and `T17 Bull`.
- A new leg clears the dart boxes of all players (`lastVisit = nil`).
- Personal checkout (SPEC §6.1): each player has a checkout style (`Player.checkoutStyleRaw`, SchemaV3): `standard`, `learned` (default, also for migrated players) or `chosen` ("My Choice": scoring number and favourite double). `CheckoutProfile` and `CheckoutPlanner` (DartsCore) find the route; a profile without clear preferences gives the standard routes (tested for all scores). "Learned" uses all completed X01 games and the darts with a known double ring (Klockan "Doubles only"), the last 90 days count two times, and needs 30 scoring-phase triples or 20 darts at a finish or at a known double (each dart counts one time for these minimums). A usual scoring target with a number from 1 to 20 is the scoring number. `CheckoutProfile.learned(playerID:analyses:now:usualScoringTarget:)` (DartsCore) calculates it; the app resolves a `CheckoutProfileRequest` in a detached task. The 3-dart setups for 50 and 101 stay. X01 only; the other modes have no checkout. `X01GameView` makes the planners off the main thread when the stats load, and uses new planners only at the start of a visit.
- The checkout route stays stable in a visit: while the darts follow the route from the start of the visit, the app shows the rest of that route (`X01State.checkoutRoute`).
- The game screen shows the checkout only for the current player, in `CheckoutBanner` above the input pad. The scoreboard rows show no checkout.
- X01 setup has a "Random order" toggle (remembered). It shuffles the players when the game starts.
- `LegWonBanner` shows after a won leg or set, until the first dart of the next leg. It comes from the state only.
- Backup: `docs/BACKUP_FORMAT.md`. Dates are seconds since 2001-01-01 (`deferredToDate`) for an exact round trip. `BackupValidator` (DartsCore) replays every game before an import. The import saves in one step and rolls back on error.
- All modes implement `DartGame` (DartsCore). The app uses one `GameSession<State>` (save, undo, replay), one `GameScreen` shell and one `ModeSetupView`. A new mode needs: an engine with tests, an entry in `GameModes.all` and `GameMode`, a setup view, a game view, a case in `ActiveGame`, and a history detail.
- Cricket: at the round limit, the best points win (cut-throat: lowest), then the most marks on the board (at most 3 for each target), else a shared win. After each dart, every player who meets the win condition wins (in cut-throat, another player's dart can make a player the lowest).
- Klockan: the variants are one choice (standard, skip, doubles only, triples only). Winners are all players who finish in the same round, ordered by darts used.
- Non-X01 darts have `setIndex = 0` and `legIndex = 0`. `visitIndex` is the round.
- Play on for places (all modes, 3+ players): engines keep `placements` (groups in place order) and `isOver`. A game is `completed` when 1st place is decided; `winnerIDs` and win statistics use 1st place only. Darts after the win are the play on; no extra field is stored. `GameSession.showsResult` / `continuePlaying()` switch between the result screen and the board. X01: the current leg continues without the winner; later legs among the rest (rotation over the remaining players). A play-on finish for a later place counts in the checkout % but is no won leg (legs won, highest checkout, best leg, leg streaks, records and the CSV count only the first finish of a leg).
- Treben (SPEC §6.5): mode ID `treben`, 2 to 8 players, Swedish rules (equal is enough from 100, on by default). The screens say "lives". The game ends when one player has lives; there is no play on. `GameEvent.lifeLost` and `.knockedOut` give a red message and an error haptic.
- Shanghai: 1 to 20 rounds (default 7). Klockan: option `innerBullOnly` (default false; old configs decode as false).
- Each setup screen has a "?" button with the rules (`RulesView`). Delete confirmations attach to the row or the toolbar button, so the dialog shows at that place.
- Statistics: `GameAnalysis` (DartsCore) replays each completed game once and keeps per-player counters; `StatsEngine` filters and adds them. The app loads and analyses the completed games in `Task.detached` with its own `ModelContext` (a `@ModelActor` runs on the main thread on this SDK) and keeps the analyses in `StatsStore` (environment). The store loads incrementally (see "Performance"); call `invalidate()` after a Replace All import, so that all games are read again and the deleted ones drop out. `StatsReportModel` calculates reports off the main thread, and an older result never replaces a newer one. Periods are half-open (`Range<Date>`).
- Statistics decisions: a dart "at a finish" must also open with Double In / Master In. Double hit rates count darts at a finish that aim at D1–D20 or the bull (50 left); a dart whose shown suggestion is another dart (10 from 50) is no attempt at the double, but still a dart at a finish for Checkout %. Visit counts (60+ …) use completed 3-dart visits that did not bust. Head-to-head: the better place wins; no place ranks last. Legs played: all legs that start while the player has no place. Cricket 5–9 mark rounds use whole visits. Combinations with equal face values sort by the higher multiplier first (`D10 · 20`). The Stats tab selects up to 4 active players by default.
- Performance: read each property of a SwiftData object one time (map to plain values, then sort); a property read is slow. Fetch the darts with `relationshipKeyPathsForPrefetching`. Backup export and import run in a detached task with their own `ModelContext`. `StatsStore` loads incrementally (only new or changed games, by `updatedAt`) and starts 2 s after launch. The timeline groups by week by default when there are more than 150 games. Possible later improvement: cache the analyses on disk to avoid the first load.
- Accessibility: the input pad keys have a fixed size, so the pad caps Dynamic Type at `.xxxLarge`. All other screens scale. List rows with an icon use an HStack (a `Label` wraps under the icon at accessibility sizes).
- `-uiTestingSampleData` (debug builds, only with `-uiTestingInMemoryStore`) fills the store with `SampleDataLoader` games for screenshots.
- Players tab: a tap opens the player statistics. Edit is a toolbar button there and a leading swipe action in the list.
- Player profile: the top sections of `PlayerStatsView` (`PlayerProfileSections`): period picker (`ProfilePeriod`, remembered in `SettingsKeys.profilePeriod`, separate from the shared filter), key numbers with the change against the previous period (only above `Gate.trendX01Darts` in both periods), consistency (sheet), "Your Board", records, strengths and weaknesses. `PersonalStatsModel` calculates `PlayerProfileReport` (DartsCore) off the main thread. The shared filter and the dashboard follow under "All Statistics".
- Target knowledge: known (mode target), suggested (one-dart finish, or the shown checkout route), assumed (the usual scoring target), unknown. A claim (strength, weakness, trend) needs its `Gate` (`Confidence.swift`) and a clear difference of the 95 % Wilson intervals. Below the gate the screen shows "Not enough data yet (n/gate)". Legacy stats never count in accuracy, zones, records or trends.
- X01 darts store the next dart of the shown checkout route (`DartThrow.suggestedTargetCode`, SchemaV4). `Player.usualScoringTargetCode` is the usual scoring target (editor section "X01 Scoring").
- Board (`HeatmapView`, `DartboardView` with `Canvas` and `DartboardLayout`): modes Hits, Doubles, Triples, Accuracy; a tap shows the numbers of the segment. The colours are the opaque `HeatScale` (pale yellow to dark red, square-root scale) with a legend. It opens from the player profile (profile period) and from the dashboard link "Board" when exactly one player is selected (`StatsReport.board`).
- Insights (A3, `Insights.swift`): the weakness candidates `WK-*` rank by "darts lost per 10 legs" (`STATS_DEFINITIONS.md` §3.4); at most 3; streaky scoring (`WK-CONS`) only as a filler. The profile compares `WK-CO` and `WK-FINDROP` with the 90 days before its period (not for All time). Insights are derived each time; there is no stored state.
- Session insights (A9): `Insights.session` compares a session (a day) with the 30 days before; order BEST, UP, DOWN, then weaknesses; at most 3. Rotation: a type that passed in one of the 3 previous sessions shows again only with a stronger value. They show on the X01 result screen and in the History session summary (`SessionSummary`), never during play.
- Aiming advice (A2, `AimingAdvice`): best double (S, else K), drift to a neighbour (K, and A with the label "Assuming you aim at …"), number and ring comparison (K only). One row and one detail sheet for insights and advice (`AdviceItem`, `AdviceRow`, `adviceSheetHost()` on the screen, not on the row).
- Advanced statistics (A8, `AdvancedStats`): the "Advanced" link of the statistics of exactly one player.
- Training (Phase 3, `Training/` in DartsCore): a "Train" section in the Play tab (`TrainingRoute`), not a tab. Training games are normal games of the modes `drill` (daily challenge, target practice, three-dart challenge), `checkoutTrainer` and `scoringDrill` (Beat Your Average), with 1 player. No new entity: history and personal bests come from the analyses (`TrainingResults`, `TrainingOverview`). The training player is remembered in `SettingsKeys.setup("training", "player")`.
- Training statistics (D5): training games never count in games played, wins, head-to-head, leaderboards, the game count of a session or the counters of other modes (`GameAnalysis.isTraining`, `TrainingModes.ids`). Training darts count in the segment distribution, the board and K accuracy. Drill darts are K targets; checkout trainer darts use the X01 target rule (`GameAnalysis.finishingDouble`) and store `suggestedTargetCode`. `HotColdZones.doubles` (S) uses X01 only.
- Drill scoring `TR-SCORE`: target 3, same number in another ring 1, else 0. The daily challenge comes from the day key (y × 10000 + m × 100 + d) with `SeededRandom`; the catalog IDs and their order (`doubles`, `triples`, `bull`, `clock-doubles`, `big-three`, `mixed`) are stored and must never change. Stored raw values: `DrillKind`, `TrainingDifficulty`. Again on a daily challenge starts the challenge of today; Again on a three-dart challenge starts a new random order (`ActiveGame.againConfig`).
- Checkout trainer: each number is an X01 leg (start score = number, so numbers are 2 or more). Dart positions: `legIndex` = number index, `visitIndex` = visit of that number. The attempt ends at the finish (`.legWon`) or at the dart limit (`.attemptFailed`). When the limit has fewer darts than the visit, the route is planned for the darts of the limit. With a 3-dart limit, the numbers are finishable (no bogey numbers).
- History: the stack uses `HistoryRoute` (`game`, `session`). A day with a game completed on that day has a "Session Summary" row.
- Charts (`StatsCharts.swift`) select a value with a tap (`chartTapSelection`), not with the long press of `chartXSelection`. A tap on the selected bar clears the selection.
- The player profile shows "All-Time High · 3 Darts": the highest X01 visit of all time (the `highestVisit` record; no busts, no old-app stats), for every period.
- Records: `PersonalRecords` (DartsCore). `events` are new records (a first value is no event); `current` is the best value of each record, also a first value. The X01 result screen shows the records of the game (`PersonalRecords.newRecords`), calculated off the main thread.
- Sessions are calendar days with at least one completed game of the player (`Sessions`). Training games are not part of a session; a day with only training is no session. "Darts per Game" leaves out training darts (`PlayerStats.trainingDarts`).
- A dart at a one-dart finish is aimed at the finishing double, unless the stored suggestion is another dart (for example 10 from 50): then the suggestion is the target. The double hit rates, the strong and weak doubles and the double streak use these targets.
- Legacy stats (SPEC §7.4): `LegacyStatsFile`, `LegacyStats` and `PlayerStats.add(legacy:)` in DartsCore (`Legacy/LegacyStats.swift`); model `LegacyPlayerStats` in `SchemaV2` (stores `playerID`, like `DartThrow`, not a relationship). Legacy data applies only to "X01 combined" or "All modes" with "All time" and the toggle on. Old-app visit counts are exclusive ranges (60–99, 100–139, 140–179, 180); the screens add them up (60+ includes 100+). Bounce-out % uses the darts of this app only. The backup always writes `legacyStats` (an empty list means none); a backup without the key is from before the feature, and Replace All then keeps the local old-app stats. The real `legacy-stats.json` is personal data and is not committed; the tests use an anonymized copy with the same numbers (`LegacyStatsFixture.swift`, a string, so that `Package.swift` needs no resources). The screens show combined numbers with no separate marks, tints or footnotes for old-app stats (owner decision); only the switch "Include old app stats" shows. Double % and Triple % are in the key numbers of "All Modes" and X01. For X01 the Leaderboard link opens `LeaderboardTablesView` (one table per category, short column titles, tap a header to sort); other modes keep the per-statistic leaderboard. The debug sample data has made-up legacy stats for two players.
- App icon: `Darts/Assets.xcassets/AppIcon.appiconset/AppIcon.png` (1024 px, no alpha), made from the owner's "Elegant dartboard with red bullseye.png". The same file is used for light and dark. The tinted slot is empty (iOS derives it).
- `@Attribute(.unique)` upserts silently. Code that inserts with a known ID must check for existing IDs first (see `BackupService` merge).
- `DartThrow` stores `playerID` (UUID), not a relationship to `Player`. `Game.playerIDs` keeps the throw order.
- Raw values that are stored and must never change: `GameMode`, `GameStatus`, `PlayerColor`, `SettingsKeys`, `CheckoutStyle`, `ProfilePeriod`, `TrebenVariant`, `BoardColour`, `RandomDifficulty`, `CheckoutClashLevel`.
- `GameConfig.isValid(playerCount:)` checks a configuration for a number of players (X01 start scores, tournaments). The game load, `BackupValidator` and `GameAnalysis` use it. A new `GameEvent` case needs every switch: `GameSession.feedbackKind`, the haptic, the message and the announcement in `GameScreen`, and the X01 analysis.
- Handicap (C2): `X01Config.startScores` (one for each player in throw order, `nil` without handicap). The setup suggests `round(base × average ÷ best average)` from the X01 average of the last 10 sessions (`Handicap`, gate `Gate.trendX01Darts`); the steppers change it in steps of 10. Equal scores for all players are no handicap: the game gets that start score. A rematch rotates the start scores with the players. The filter and the records use the base start score; handicap legs have no leg length (no best leg, darts per leg, leg consistency) and no leg comebacks.
- King of the Hill (C3): `TrebenConfig.variant` (`lives`, `kingOfTheHill`) and `pointsToWin` (1–20, default 5). A beat gives 1 point and the hill (`TrebenState.king`); at the points target the round ends, then the players place by points. `GameEvent.pointScored` gives a yellow crown message. Lives lost per game counts only games with lives.
- Comebacks (C7) and the head-to-head detail (C8): definitions in `docs/STATS_DEFINITIONS.md` §3.5b. C1 (compare) is the existing Key Numbers comparison of several players. C4 is dropped.
- Tournaments (C5, SPEC §6.6): X01 knockout for 3–8 players; `TournamentConfig` (rules + one legs target for each round; the setup keeps 3 targets and `forPlayers` takes the last ones), `Bracket` (4 or 8 places, standard seeding, byes to the top seeds). Model `Tournament` (SchemaV5) and `Game.tournamentID`, `tournamentRound`, `tournamentMatch`. The bracket comes only from the seeding and the completed match games (`TournamentService.bracket`); `GameSession` updates the champion at a win and at an undo. No rematch for a match. History does not delete a completed match of an existing tournament (`Game.canDeleteFromHistory`). Delete Tournament deletes the matches in progress and keeps the completed ones as normal games. A player of a tournament cannot be deleted (only archived). The backup has `tournaments` and the `tournament` link of a game; the validator checks the bracket. A merge links the games that are already on the iPhone and calls `TournamentService.repair` (a game that does not fit its bracket becomes a normal game). `TournamentView` replays the completed matches for the legs in a detached task.
- Personal finish model (E2, `FinishModel.swift`): `SegmentModel` keeps 5 outcome classes for each aimed segment (hit, same number, left and right neighbour, miss), learned from the darts with a target level other than unknown and shrunk to the standard spread with a prior weight of 15. `FinishPlanner` is a dynamic program over the remaining score (1–180) and the darts left; its value adds 0.5 × the 3-dart finish chance of the leave, a bust is worth 0. `CheckoutPlanner` with style "Learned" uses: the model route when every segment of the route has 30 darts and its value is 0.03 better than the standard route; else the profile cost search; else the standard route. The 3-dart setups for 50 and 101 stay.
- Strategy screen (`StrategyView`, the "Strategy" link in "Your Game" of the profile): best scoring target (E1, `ScoringTargets`, gate 100 darts, "best" only when the 95 % intervals do not overlap) and the Double Out routes where the personal route differs (`CheckoutComparison`).
- Achievements (G9): `RecordKind.achievements` in `Records.swift`, the same detection as the records; the Records screen lists all with "Not Yet" and the goal. Definitions: `STATS_DEFINITIONS.md` §3.2.
- Undo Last Visit (G6): `GameSession.undoVisit` deletes the darts of the last visit (same player, set, leg and visit) with one replay. It is in the "More" menu of the game header and in a long press on the Undo key.
- Presets (G7): `SetupPresetStore` stores the presets of a mode as JSON in `SettingsKeys.setup(modeID, "presets")`, at most 12. The name sheet is `PresetNameSheet` (an alert with a text field ran Cancel on Save).
- CSV export (G8): `CSVExport` (DartsCore) makes games, legs, visits and darts tables from the `BackupFile`; Settings → Backup → "Export CSV Tables". Columns in `docs/BACKUP_FORMAT.md`. Test the CSV only in memory.
- Game notes (G4) are dropped (owner decision after Phase 5). There is no SchemaV6 for notes.
- Numbers use the locale of the device (a decimal comma on a Swedish iPhone). Owner decision.
- Klockan: each row shows the last visit of the player, and the strip above the pad shows the current visit. A hit is green with a check mark (`KlockanState.lastVisitHits(of:)`, `currentVisitHits`).
- Colours: `AccentColor` is dark enough for white text (light 4.7:1, dark 3.6:1). Green text uses `Color.goodText`, not the system green (too light on white). Red text uses `Color.badText`. The dart chips use `Color.doubleText` and `Color.tripleText`. All of them are 4.5:1 or more on the scoreboard cards.
- X01 scoreboard rows (`X01ScoreboardRow`) stay compact, so that 4 players fit without a scroll (owner decision). Left: the name, then the labelled numbers (`Legs`, `Darts` of the leg, `Avg` of the game; grey labels, bright values). Right: the remaining score, then the last visit as 3 small dart chips with "=30" or "Bust" (`LastVisitChips`). The chips have fixed widths and placeholders. The numbers line is one text, so that it scales as a whole and the average is never cut off. At accessibility text sizes the row stacks (name and score, then the numbers, then the chips); the text size alone selects the layout. The checkout row of the panel says "Checkout".
- Form colour (`FormComparison`, DartsCore): the X01 `Avg` (Cricket: `MPR`) of the game against the all-time value of the player (X01: all completed X01 games and the old-app stats; Cricket: all completed Cricket games). Green ▲ at +1.0 or more (Cricket +0.1), red ▼ at −1.0 or less, else no colour. No colour below 9 darts of the player in the game (`Gate.gameDarts`; 90 showed no colour in most games, owner decision) or 300 all-time darts. The X01 baseline always includes the old-app stats, also when the Stats switch is off. The baselines come from `StatsStore` in a detached task. A tap shows "This Game · All-Time" with the darts and, below the gates, "Not enough data yet"; it closes after 3 s or at the next dart. Shanghai and Klockan have no comparison.
- `-uiTestingScoreboardGame <players>` (debug, with `-uiTestingSampleData`) adds a seeded X01 game in progress for the scoreboard screenshots (`testScoreboardScreens`).
- Colours (SPEC §6.7, `ColoursState`): mode ID `colours`. The colour of each round comes from `ColoursConfig.seed` (`SeededRandom`, `next() % 4` in the order of `BoardColour.allCases`). Never change the draw: `ColoursTests.drawIsFrozen` checks it. The setup and a rematch make a new seed (`ColoursConfig.random`); the remembered setup keeps only the rounds. Shanghai and Colours share the score grid `RoundScoreBoard`. The darts have no known target (no K level).
- Random (SPEC §6.8, `RandomGame`): `PlayRoute.random`, `RandomGameSetupView` with `ModeSetupView` and the setup key `random`. Start draws the game and shows `RandomGameReveal` (Play, Draw Again); the game starts after the sheet closes. The drawn game is a normal game of its mode.
- Showdown (SPEC §6.9, `ShowdownState`): mode ID `showdown`. The engine wraps `KlockanState` and sets the variant of each round from `ShowdownConfig.twist(round:)` (value `round + 1` of `SeededRandom(seed)`, `% 4`, index into `ShowdownConfig.twists`). Never change the draw: `ShowdownTests.drawIsFrozen` checks it. Start and Rematch make a new seed. The statistics use `KlockanCounters` (`PlayerGameAnalysis.showdown`).
- Checkout Clash (SPEC §6.10, `CheckoutClashState`): mode ID `checkoutClash`, 2 to 8 players. The targets come from `CheckoutClashConfig.targets` (`SeededRandom(seed)`, `next() % count` into `CheckoutClashLevel.targets`). Never change the draw: `CheckoutClashTests.drawIsFrozen` checks it. A checkout gives the event `.playerFinished`. The score grid is `RoundScoreBoard` with `cellText` (score left) and the target in the first column. The route is the standard Double Out route (no personal route, no stored suggestion).
- Dart Cartographer (SPEC §6.11, `CartographerState`): mode ID `cartographer`, 2 to 8 players, empty config. A win ends the game at once, without equal turns; no play on. `GameEvent.claimed` (also The Heist and Double or Nothing) gives a message in the accent colour (`GameMessage.Style.claim`, flag icon), a medium haptic and an announcement; the view gives the text with `GameScreen.claimText`. The board is `DartboardView` with `wedgeLabels` (the initials of the owner), so that the owner never shows by colour alone.
- The Heist (SPEC §6.12, `HeistState`): mode ID `heist`, 1 to 8 players, co-operative. The locks come from `HeistConfig.targets` (`SeededRandom(seed)`, `next() % 21`, a repeat of the lock before is skipped). Never change the draw: `HeistTests.drawIsFrozen` checks it. A win gives all players 1st place; a loss (the alarm) ends the game without places: `DartGame.isFinished` is `!placements.isEmpty || isOver`, so the loss is a completed game with no winners. `GameScreen.gameOverText` and `ResultScaffold.headline` / `systemImage` give the team result. `GameAnalysis.isCoop`: head-to-head leaves it out. A Heist game counts in the games played, but never in the wins or the win % (`PlayerStats.coopGames`, owner decision): the team result is no win against other players. The Heist statistics hide "Wins" and "Win %" ("Heists Cracked %" is the team result).
- Double or Nothing (SPEC §6.13, `DoubleOrNothingState`): mode ID `doubleOrNothing`, 1 to 8 players, 1 to 20 rounds. The bank is a step of the engine (`DartGame.bank()`, `canBank`; the other modes use the defaults), not a dart. `DartThrow.bankedAfter` (SchemaV6) stores it with the dart before it; `replay(…banks:)`, `StatsGameInput.banks`, the backup key `banked` and the CSV column `banked` carry it. `GameSession.bank()`; `undo()` removes a bank after the last dart before the dart. `BackupValidator` rejects a bank where `bank()` fails. Only Double or Nothing reads `bankedAfter` (performance).
- Klockan rows (`KlockanRow`) have one size for all players and turns: one target font size, a fixed dart count, and dart slots with placeholders. At accessibility text sizes the slots go below the dart count.
- The 60+, 100+ and 140+ counts include the higher visits (owner decision, `X01Counters.visits60Plus` …). The Stats tab shows them for each player in the "Scoring" card (X01 and All Modes).
- If the store cannot open, the app shows `StoreErrorView`. It never deletes or recreates the store.

## Glossary

Use these words in the same way on all screens, in messages and in documentation. Buttons and titles use Title Case. Footers and messages use sentence case.

- **Game**: one game of any mode, from Start to the result. The app does not use "match".
- **Set**, **Leg**: the parts of an X01 game. A game has legs, and optionally sets of legs.
- **Session**: all games of one player on one calendar day, without training games. "Last 10 Sessions" are the last 10 days with a completed game that is not training.
- **Round**: each player throws one visit. The header shows "Round 3". Cricket, Shanghai and Klockan count rounds.
- **Visit**: the darts of one player in one turn, at most 3.
- **Dart**: one thrown dart. A miss and a bounce-out are darts.
- **Checkout**: the darts that finish a leg, and the suggested route ("Checkout T20 D20").
- **Bust**: a visit that goes below 0 or breaks the out rule. The score goes back to the start of the visit.
- **Life**: one of the lives of a Treben player. A player with no lives is out.
- **Rematch**: the same game again with the same players. The next player in the throw order starts.

## UX rules

From the UX pass (`docs/UX_AUDIT.md`):

- The game screen: the active player panel and the pad stay at the bottom. The pad never moves and its keys stay 56 pt. Messages (bust, undo, next player, leg won) float over the board and never move the layout.
- No confirmation during play. Undo instead. Confirm only rare actions that you cannot undo, with a specific text and a button named for the action.
- Every state change has text, colour and a haptic together. Respect Reduce Motion (fades instead of movement).
- The game screen caps Dynamic Type at `.accessibility2`. All other screens scale fully.
- Stat cards show in `StatCardGrid` (2 columns, the cards of a row have the same height).
- Stats: one filter summary row that opens a sheet. 4 key numbers (X01: 6, with Double % and Triple %) with the change against the previous period to the same point ("vs last week so far"). The Stats tab and the player statistics share the remembered filter.
- Rematch: only when all players of the game are active (not archived).

## Build and test

Simulator: use **iPhone 17** (UDID `AE09E9C9-736E-485C-BCC2-A98A46682F5E`, iOS 27.2). It has the same size class as the owner's iPhone 15.

`xcode-select` points to the Command Line Tools on this Mac. Set `DEVELOPER_DIR` for each command:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

# Core logic tests (fast, no simulator)
cd Packages/DartsCore && swift test

# App build for the simulator
xcodebuild -project Darts.xcodeproj -scheme Darts \
  -destination 'platform=iOS Simulator,name=iPhone 17' build

# App unit tests (persistence, undo), without the UI tests
xcodebuild -project Darts.xcodeproj -scheme Darts \
  -destination 'platform=iOS Simulator,name=iPhone 17' -skip-testing:DartsUITests test

# One UI test class or one UI test (for the screen that the change touches)
xcodebuild -project Darts.xcodeproj -scheme Darts \
  -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:DartsUITests/StatsUITests test

# All tests, with the UI test classes in parallel on 4 simulator clones
xcodebuild -project Darts.xcodeproj -scheme Darts \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -parallel-testing-enabled YES -parallel-testing-worker-count 4 test
```

When to run which tests (the UI tests are slow, the other tests are fast):

- After each change: `swift test`, the app build and the app unit tests (`-skip-testing:DartsUITests`). These take about 1 minute.
- If the change touches a screen: also run the UI test class of that screen with `-only-testing:`.
- At the end of a phase, and before a push: run all tests in parallel.
- Do not run the full UI suite after each small change.

Results on 2026-12-11 (iPhone 17 simulator): `swift test` 8 s, app unit tests 35 s (with the build), all tests in parallel 6.8 min. Before the parallel classes, the full run took 28 min.

UI test classes (`DartsUITests/`, all subclasses of `DartsUITestCase`): `DartsUITests` (main X01 flows, rematch, player editor), `ModeUITests` (other modes, play on, delete), `NewModeUITests` (Klockan rows, Colours, Random), `TrainingUITests`, `StatsUITests`, `ProfileUITests` (profile, board, strategy, presets), `PolishUITests`, `CompetitionUITests` (handicap, King of the Hill, tournament, scoreboard), `PartyModeUITests` (Showdown, Checkout Clash, Dart Cartographer, The Heist, Double or Nothing) and `ScreenshotTourUITests` (screenshots only). The parallel test runner gives each class to a simulator clone, so a new UI test goes into the class of its area. Keep each class below about 2 minutes.

UI test speed rules:

- Use `element.appears(within:)`, not `waitForExistence(timeout:)`. In the test log, `waitForExistence` checked first after about 1 s, also when the element existed already.
- To check that an element goes away, use `XCTAssertTrue(element.waitForNonExistence(timeout:))`, not `XCTAssertFalse(element.appears(within:))`.
- In UI tests (`-uiTestingInMemoryStore`), the app turns off UIKit animations (`DartsApp.init`).
- Before a screenshot, use `pauseForScreenshot(_:)`, not `sleep`. It waits only when `TEST_RUNNER_SCREENSHOT_DIR` is set.

Performance with about 2 years of daily games (`SampleGames` in DartsCore generates them):

```sh
# Core, release build
cd Packages/DartsCore && swift test -c release -Xswiftc -enable-testing --filter PerformanceTests

# App with an on-disk store, release build (about 1 minute)
TEST_RUNNER_RUN_PERFORMANCE_TESTS=1 xcodebuild -project Darts.xcodeproj -scheme Darts \
  -configuration Release ENABLE_TESTABILITY=YES \
  -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:DartsTests/PerformanceAppTests test
```

Results on 2026-12-02 (simulator on the Mac, release, 4,000 games, 291,000 darts): replay of 1,000 darts 0.05 ms, analysis of all games 0.11 s (core), first statistics load 5.2 s and later loads 0.12 s (background), report 0.02 s, resume of a 357-dart game 0.007 s, backup export 7.8 s, import 24 s (background, with a progress overlay), backup file 61 MB.

Review screenshots of the main screens with sample data (debug only, in-memory store):

```sh
xcrun simctl ui <simulator-id> appearance dark   # or light
TEST_RUNNER_SCREENSHOT_DIR=<dir> TEST_RUNNER_SCREENSHOT_PREFIX=dark [TEST_RUNNER_LARGE_TEXT=1] \
  xcodebuild ... -only-testing:DartsUITests/ScreenshotTourUITests/testReviewScreenshots test
```

The UI tests start the app with `-uiTestingInMemoryStore`, so they do not touch real data. To save screenshots, set `TEST_RUNNER_SCREENSHOT_DIR=<dir>`. The tours in `ScreenshotTourUITests` (`testReviewScreenshots`, `testUXAuditTour`) run only when `TEST_RUNNER_SCREENSHOT_DIR` is set. Without it, the test runner skips them.

The `appintentsmetadataprocessor` line "Metadata extraction skipped" is a tool log line, not a compiler warning.

## Architecture

- `Packages/DartsCore` – local Swift package. Pure Swift. Do not import SwiftUI or SwiftData. It contains `Segment`, `Dart`, game configs, game state, one rules engine for each mode, the checkout calculator and the statistics calculator. `swift test` covers all of it.
- `Darts` (app target) – SwiftUI views, `@Observable` view models, the SwiftData persistence layer, and the mapping between SwiftData models and `DartsCore` types.

### The dart log is the only truth

- The app persists a game as configuration + ordered players + an ordered list of darts. Nothing else is truth.
- All game state comes from a replay: `state = engine.replay(config, players, darts)`.
- Undo deletes the last dart and replays. There is no other undo mechanism.
- The view model caches the state and applies new darts incrementally (`state.applying(dart)`). Full replay occurs only on load and undo. A test must show that incremental application equals full replay for random dart sequences.
- A replay of about 1,000 darts must take much less than 1 ms. Keep engines low on allocations.
- Statistics come from the stored darts, so new statistics work for all old games.

### Segments

`miss` (0), `bounceOut` (0), `single(1...20)`, `double(1...20)`, `triple(1...20)`, `outerBull` (25), `bull` (50, counts as a double). Miss and bounce-out count as thrown darts, are never a hit, and the statistics keep them separate.

### Persistence

- `VersionedSchema` (SchemaV1) and `SchemaMigrationPlan` from the start.
- Models: `Player`, `Game` (config as Codable data, `isImported` default false), `DartThrow` (cascade delete with its game).
- Save after each dart and each undo.
- A player with games cannot be deleted. Archive the player instead.
- Only completed games count in statistics.

## Rules (summary of `docs/SPEC.md` §6)

### X01
- Start: 101–901 in steps of 100, or custom. In: Straight / Double / Master (double or triple). Out: Straight / Double / Master. Bull is a double.
- Before a player opens, darts score 0 but count.
- Bust: score below 0, or exactly 0 with a dart that does not satisfy the out rule, or 1 left with Double Out or Master Out. A bust ends the visit, the score goes back to the start of the visit, and the darts count.
- Match: legs and optional sets, "First to N" or "Best of N". The first player rotates each leg. Each set starts with the next player in the rotation.
- Checkout: show a route when a finish is possible with the darts left. Prefer D20, D16, D8, D18, D12, Bull. Bogey numbers (Double Out): 169, 168, 166, 165, 163, 162, 159. Test the full table from 2 to 170.

### Cricket
- Targets 15–20 and Bull. Marks: single 1, double 2, triple 3, outer bull 1, bull 2.
- Three marks close a number. Extra marks score (Bull = 25 for each mark) only while at least one opponent has the number open.
- Win: all seven closed and points ≥ each opponent.
- Cut-throat: points go to opponents who have the number open. Lowest score wins.
- Round limit (default 20): highest points wins, then most marks, else draw.

### Shanghai
- Round N targets N. 7 rounds (default) or 20 rounds. Only N scores: N, 2N, 3N.
- Single + double + triple of N in one visit (any order) is an instant win.
- Else the highest total wins. A tie at the top is a draw (shared win).

### Klockan (Around the Clock)
- Hit 1 to 20 in sequence, then Bull (outer bull or bull).
- Default: single, double and triple each count as one hit. The player continues at the next target in the same visit.
- Options: Skip mode (double +2, triple +3, capped at 20 before Bull), Doubles only, Triples only. The Bull target always accepts outer bull and bull.
- Equal turns: the round completes so each player has the same number of visits. All players who finish in that round share the win, ranked by darts used.

## Statistics (summary of `docs/SPEC.md` §7)

Only completed games. All formulas live in `DartsCore` with a doc comment and tests.

- **3-dart average** = points ÷ darts × 3. Busted visits score 0, and their darts count. Darts before opening score 0 and count.
- **First-9 average** = average of the first 9 darts of each leg (fewer if the leg is shorter).
- **Checkout %** = legs finished ÷ darts at a finish. A dart at a finish is a dart thrown when one dart can finish under the out rule (Double Out: 2–40 even, or 50). Only for Double Out and Master Out.
- Highest checkout, best leg (fewest darts), average darts for each leg.
- Visit counts 60+, 100+, 140+, 180 (each includes the higher visits), highest visit (busted visits excluded). Busts, legs won and win %, matches won and win %.
- Double hit rate for each double (D1–D20, Bull) when the player shoots at a finish.
- **Cricket:** MPR = marks ÷ darts × 3, 5–9 mark rounds, hit % on cricket targets, marks for each target, win %.
- **Shanghai:** average score, best score, number of Shanghais, hit % for each number.
- **Klockan:** average and best darts to finish, hit % for each target, win %.
- **All modes:** games played, wins, win %, head-to-head records.
- **Segment distribution:** counts for Miss, Bounce-out, 1–20, 25, D1–D20, Bull, T1–T20, totals for each number, bounce-out count and %.
- **Visit combinations:** the darts of one visit (1–3 darts). Order-independent by default, canonical order is highest value first. Toggle "Exact order". Segments stay exact (`D20` ≠ `20 + 20`). Miss = `0`, bounce-out = `B`. Visit score = plain sum of face values (Bull = 50), with no mode rules.

## Working agreement

- Work in the phases of `docs/SPEC.md` §12. After each phase, stop, summarize, list open points, and wait for "continue".
- Run logic in `swift test`. Run the UI in the simulator. The owner tests on the phone.
- Add `#Preview`s with sample data for each main view.
