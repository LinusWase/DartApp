# Darts Scorer – Project Specification

You are building a personal iOS darts scoring app in this folder. Read this entire file before writing any code. It is the source of truth; if something here is ambiguous, ask before guessing.

---

## 1. Context

- **Owner:** one person, installing on their own iPhone 15 (latest iOS) from Xcode on a MacBook Pro with a **free Apple ID (Personal Team)**.
- **Usage:** a group of colleagues plays at an office dartboard every day. One phone is used to score for everyone (1–8 players per game).
- **Data:** 100% local on the device. No accounts, no network, no cloud, no analytics, no ads.
- **Language:** English UI.
- **Priorities, in order:** (1) correct rules and never losing data, (2) fast and smooth input with zero lag, (3) clean modern Apple-style design, (4) easy to extend with new features.

### Free Personal Team constraints
- Do **not** add capabilities that a free account can't sign: no iCloud/CloudKit, no Push, no App Groups, no Sign in with Apple, no HealthKit, no widgets/extensions that need App Groups.
- The app has to be reinstalled from Xcode every 7 days. Data survives reinstalls **only if the bundle identifier never changes**, so never change the bundle ID or the product module setup.

---

## 2. Tech stack & architecture

- **Swift + SwiftUI, SwiftData, Swift Charts.** No third-party dependencies.
- Use the newest Swift language mode and SDK available in the installed Xcode. Deployment target: iOS 18.0 (or newer if the installed Xcode requires it).
- Portrait only, iPhone only. Support Light and Dark mode (follow the system).

### Module layout
1. **`DartsCore`** – a local Swift Package inside the repo (`Packages/DartsCore`). Pure Swift, **no SwiftUI/SwiftData imports**. It contains:
   - Value types: `Segment`, `Dart`, game configs, game state.
   - One rules engine per game mode (X01, Cricket, Shanghai, Klockan).
   - Checkout suggestion calculator.
   - Statistics calculator.
   - All of it is covered by unit tests runnable with `swift test` (fast, no simulator needed).
2. **App target** – SwiftUI views, view models (`@Observable`), the SwiftData persistence layer, and mapping between SwiftData models and `DartsCore` types.

### Core design principle: the dart log is the only truth
- A game is stored as its **configuration + players in order + an ordered list of darts**. Nothing else is persisted as truth.
- The game state (scores, whose turn it is, legs/sets won, busts, marks, winner) is always **derived by replaying the darts** through the pure rules engine: `state = engine.replay(config, players, darts)`.
- **Undo** = delete the last dart and replay. That's the only undo mechanism, so it can never get out of sync.
- Replaying ~1,000 darts must take well under 1 ms. Keep the engines allocation-light. Cache the current state in the view model and apply new darts incrementally (`state.applying(dart)`). Use full replay only on load and undo. Add a unit test asserting that incremental application == full replay for random dart sequences.
- Statistics are computed from the stored darts, so new statistics added later automatically work for all historical games.

### Dart model
- `Segment`: `miss` (0), `bounceOut` (0), `single(1...20)`, `double(1...20)`, `triple(1...20)`, `outerBull` (25), `bull` (50, counts as a double).
- **Miss** = the dart landed outside the scoring area. **Bounce-out** = the dart hit the board but fell out. Both score 0, count as a thrown dart, and never count as a hit in any mode. They're stored and shown **separately** in statistics.
- Each persisted dart has: id (UUID), game, player, sequence index, set index, leg index, visit (round) index, dart-in-visit index (0–2), segment, timestamp.

---

## 3. Persistence (SwiftData)

- Use a **`VersionedSchema` (SchemaV1) and a `SchemaMigrationPlan` from day one**, even with only one version. Every future model change must add a new schema version with a migration. **Never** change models in a way that wipes or invalidates existing data.
- Models (suggested):
  - `Player`: id, name, colour/emoji avatar, createdAt, isArchived.
  - `Game`: id, mode, config (Codable, stored as data/JSON), ordered player ids, status (`inProgress`, `completed`), createdAt, updatedAt, completedAt, winner player id(s), `isImported` (Bool, default false – reserved for a possible future import of old stats).
  - `DartThrow`: fields from §2, related to its game (cascade delete) and player.
- **Save immediately after every dart and every undo.** Force-quitting the app or a crash mid-game must lose nothing.
- Deleting a player is never allowed if they have games. Archive instead: hidden from the player picker, but all stats are kept. Players with zero games may be deleted.

---

## 4. Game lifecycle

- Statuses: **in progress** and **completed**.
- Leaving a running game shows two choices: **"Save & Exit"** (stays in progress and can be resumed anytime) or **"Discard Game"** (deleted after a confirmation).
- In-progress games appear at the top of the Play tab as "Resume" cards, and in History.
- **Only completed games count towards statistics.** In-progress games are excluded everywhere in stats.
- When the winning dart is thrown, show a result screen (winner, key stats of the match). Undo is still available on that screen. Undoing the winning dart reopens the game as in progress.
- Completed games can be deleted from History (with confirmation); stats update accordingly.
- Keep the screen awake during a game (`isIdleTimerDisabled = true`) and restore it when leaving the game screen or when the app goes to the background.

---

## 5. Input (all game modes)

**Every game is scored dart by dart**, including X01.

- Input pad, fixed at the bottom of the game screen (the owner likes this layout from the old app):
  ```
  [ 1 ][ 2 ][ 3 ][ 4 ][ 5 ][ 6 ][ 7 ]
  [ 8 ][ 9 ][10 ][11 ][12 ][13 ][14 ]
  [15 ][16 ][17 ][18 ][19 ][20 ][25 ]
  [ 0 ][Bounce][ DOUBLE ][ TRIPLE ][ Undo ]
  ```
  - `0` = Miss, `Bounce` = bounce-out. Both register one dart immediately.
  - **DOUBLE** and **TRIPLE** are toggles: tap one (it highlights), then a number. The toggle resets after each dart. **DOUBLE + 25 = Bull (50).** TRIPLE + 25 isn't allowed, so the 25 key is disabled while TRIPLE is active.
  - Give DOUBLE, TRIPLE and Undo distinct colours (tinted system colours), and make all keys large, evenly spaced tap targets.
- **Undo** button: removes the latest dart (even across visits and players) so it can be re-entered.
- Show the current visit's three dart slots (e.g. `T20 · 19 · –`) and the visit total.
- A visit ends automatically after 3 darts, a bust, or a finish. Advance to the next player immediately, with a subtle animation. No confirmation dialog, because speed matters.
- Big tap targets designed for one-handed use while standing at the board. Input must feel instant: no blocking work on the main thread when tapping.
- Haptics: a light tap for each dart, distinct feedback for bust, leg won, and match won. Sounds off by default (toggle in Settings).
- In modes where only some segments matter (Cricket, Shanghai, Klockan), still allow any segment to be entered, but visually highlight the relevant targets.

---

## 6. Game modes & rules

### 6.1 X01
- **Start score:** 101, 201, 301, 401, 501, 601, 701, 801, 901, or a custom value.
- **In:** Straight In / Double In / Master In (double or triple). Before a player has "opened", darts score 0 but still count as thrown.
- **Out:** Straight Out / Double Out / Master Out (double or triple). Bull (50) counts as a double.
- **Bust:** the visit ends immediately and the score reverts to the score at the start of the visit if:
  - the score goes below 0, or
  - it hits exactly 0 with a dart that doesn't satisfy the out rule, or
  - with Double Out it leaves 1 (with Master Out, also leaves 1).

  Busted darts count as thrown, and the visit scores 0.
- **Match format:** legs and optional sets, each "First to N" or "Best of N". The starting player rotates each leg (and each set starts with the next player in rotation).
- **Checkout suggestion:** when a finish is possible with the darts left in the visit under the current out rule, show the recommended route (e.g. `T20 T20 Bull` for 170, `T20 D20` for 100, `D16` for 32). Use standard professional routes: prefer finishing on D20, D16, D8, D18, D12, Bull. Show "No checkout" for bogey numbers (169, 168, 166, 165, 163, 162, 159 with double out). Unit-test the full table from 2 to 170.
- **Personal checkout:** each player has a checkout style in the profile: **Standard** (the routes above), **Learned** (default) or **My Choice** (a scoring number and a favourite double). Learned uses the number with the most triples in the scoring phase (more than 170 left) and the hit rate of each double at a finish, from all completed X01 games (the last 90 days count two times). A personal route replaces the standard route only when it is clearly better for the player, so a player without clear preferences gets the standard routes. Example, 38 left: a player who aims at 20 and hits D9 much better than D19 gets `20 D9`; a player who aims at 19 keeps `D19`.
- Scoreboard: one row/card per player, stacked vertically, with the active player clearly highlighted. Each row shows:
  - remaining score (large) and name
  - the three dart boxes of their current or last visit (e.g. `T20 · D25 · 20`) with the visit total underneath
  - sets/legs won, darts thrown in this leg, and 3-dart average for this match
  - the checkout suggestion when available
- Header: mode summary, e.g. "501 · Double Out · First to 3 legs".

### 6.2 Cricket (standard rules)
- Targets: 15, 16, 17, 18, 19, 20 and Bull.
- Marks: single = 1, double = 2, triple = 3; outer bull = 1 mark, bull = 2 marks.
- Three marks close a number. Additional marks on a number you've closed score its value (Bull = 25 per mark) **only if at least one opponent hasn't closed it**. Once everyone has closed a number, it's dead.
- **Win:** close all seven targets **and** have points ≥ every opponent. If you close everything but trail on points, keep throwing to score.
- Options: **Cut-throat** (points go to opponents who haven't closed the number, lowest score wins). **Round limit** (default 20; when reached, highest points wins, tie → most marks, still tied → draw).
- Scoreboard: classic cricket board with mark symbols (/, X, Ⓧ), points, current round.

### 6.3 Shanghai
- Round N targets number N. Options: **7 rounds (default)** or **20 rounds**.
- Only the current round's number scores: single = N, double = 2N, triple = 3N. All other segments score 0.
- **Shanghai:** single + double + triple of the round's number within one visit (any order) = instant win.
- Otherwise, the highest total after the last round wins. A tie at the top = draw (shared win).
- Scoreboard: per-round score grid per player, highlighting the current round.

### 6.4 Klockan (Around the Clock)
- Hit 1 → 20 in order, then Bull (outer bull or bull both count) to finish.
- **Default:** single, double and triple all count as one hit on the current target. After a hit, the player continues with the remaining darts in the visit at the next target.
- Options: **Skip mode** (double advances 2 targets, triple advances 3, capped at 20 before bull), **Doubles only**, **Triples only** (bull target always accepts outer bull/bull).
- **Equal turns:** when a player finishes, the round is completed so every player gets the same number of visits. Everyone who finishes in that round shares the win, ranked by darts used.
- Scoreboard: each player's current target and progress (1–20 + Bull track).

### 6.5 Treben (Legs, Beat the Score)
- 2 to 8 players. Each player starts with 3 lives (option: 1 to 9). Each visit has 3 darts and scores the face values (bull 50, outer bull 25).
- The first visit of the game sets the score to beat. It cannot lose a life.
- Each later visit must score more than the visit just before it. Else the player loses a life. The score of a failed visit is the next score to beat all the same.
- Option **Equal is enough from 100** (Swedish rules, default on): when the score to beat is 100 or more, an equal score keeps the life.
- A player with no lives is out, and the turn skips the player. The last player with lives wins. The other places go in the reverse order of the knock-outs.
- The screens say "lives", not "legs", because "leg" is a part of an X01 game.
- Scoreboard: one row for each player with the lives as hearts and the last visit. The panel shows "Beat 87" (or "Equal 120 to stay") and the visit total.
- Statistics: visit average, survival % (visits that kept the life ÷ visits with a score to beat), lives lost per game, highest visit, win %.
- **King of the Hill** (variant, C3): no lives. A visit that beats the score to beat (the same rule, also "equal is enough") wins 1 point, and the player takes the hill (a crown on the board). A visit that does not beat it wins nothing. Each visit is the next score to beat. The streak counts the visits in sequence that beat the score. When a player has the points target (1 to 20, default 5), the round ends, so that all players have the same number of visits. Then the players place by points. Equal points share a place. Lives lost per game uses only games with lives.

### 6.6 Tournament (knockout, C5)
- 3 to 8 players. Each match is a normal X01 game of 2 players. The winner goes to the next round. The loser is out. The winner of the final is the champion.
- All matches use one start score and one in and out rule. Each round has its own legs target ("First to N" or "Best of N"). A tournament has no sets and no handicap.
- The player order of the setup is the seeding (seed 1 first). "Random order" draws the seeding.
- The bracket has 4 places for 3–4 players (semi-finals and final) and 8 places for 5–8 players (also quarter-finals). The first round uses the standard seeding: 1 v 4 and 2 v 3, or 1 v 8, 4 v 5, 2 v 7 and 3 v 6. A place without a player is a bye: the top seeds go to the next round without a match.
- The winner of match `i` of a round plays match `i / 2` of the next round. The higher seed throws first.
- Progression is automatic: the bracket comes only from the seeding and the completed match games. Nothing else is stored. The tournament screen shows the next playable match with "Start Match" (or "Resume Match"), the rounds with the legs won, and the champion.
- A match has no rematch. A completed match game cannot be deleted from History while its tournament exists, because later matches depend on its winner. A match in progress can be discarded. Delete Tournament deletes the matches in progress; the completed matches stay as normal games.
- Statistics: the match games are normal X01 games and count in all statistics.
- Active tournaments show in the Play tab. All tournaments show in History (toolbar button "Tournaments").

### 6.7 Colours
- 1 to 8 players. 1 to 20 rounds (default 10). Mode ID `colours`.
- Each round has a colour: white, dark, green or red. All players throw at the same colour. The colours come from a seed in the configuration, so that a replay gives the same colours. Start and Rematch make a new random seed.
- A dart on the colour of the round scores its face value. All other darts score 0.
- The colours of a standard board: the singles of 20, 18, 13, 10, 2, 3, 7, 8, 14 and 12 are dark, and their double and triple rings are red. The singles of the other numbers are white, and their rings are green. The outer bull (25) is green, the bull (50) is red.
- After the last round, the players place by total. Equal totals share a place. There is no play on.
- The game screen shows the colour of the round above the pad, and the pad highlights the numbers with that colour.
- Statistics: average score, best score, colour hit % (darts on the colour ÷ darts), win %.

### 6.8 Random
- The "Random" row of New Game. The setup has the players and a difficulty: Easy, Normal or Hard.
- Start draws one of X01, Cricket, Shanghai, Klockan, Treben, Colours, Showdown, Checkout Clash, Dart Cartographer, The Heist and Double or Nothing, with equal chances (Treben, Checkout Clash and Dart Cartographer only with 2 players or more). A sheet shows the drawn game with "Play" and "Draw Again".
- The settings of each difficulty:
  - X01: Easy 301 Straight Out, Normal 501 Double Out, Hard 501 Double In and Double Out. One leg.
  - Cricket: Easy and Normal standard, Hard cut-throat.
  - Shanghai: 7, 10 or 20 rounds. Klockan: Skip, Standard or Doubles only. Treben: standard. Colours: 5, 10 or 20 rounds.
  - Showdown: standard (all difficulties). Checkout Clash: 5 rounds with Easy, Normal or Hard targets. Dart Cartographer: standard (no options). The Heist: 3 locks and alarm 25, 5 locks and alarm 25, or 7 locks and alarm 20. Double or Nothing: 3, 5 or 8 rounds.
- The game is a normal game of the drawn mode. Nothing else is stored.

### 6.9 Showdown (Around the Board: Showdown)
- 1 to 8 players. Mode ID `showdown`. The setup has no options.
- The Klockan race: hit 1 to 20 in sequence, then Bull. The outer bull (25) and the bull (50) both finish.
- Each round has a twist for all players: Standard, Skip, Doubles only or Triples only (the Klockan variants). The twists come from a seed in the configuration (`ShowdownConfig.twist(round:)`), so that a replay gives the same twists. Start and Rematch make a new random seed.
- The other rules are the Klockan rules: equal turns, players who finish in the same round share the place (listed by darts used), play on for places.
- The game screen shows the twist of the round above the pad.
- Statistics: average darts to finish, best (fewest darts), target hit %, win %. A dart in a Doubles only or Triples only round has a known target ring.

### 6.10 Checkout Clash
- 2 to 8 players. 1 to 20 rounds (default 5). Mode ID `checkoutClash`.
- The level sets the targets: Easy 2–60, Normal 61–100, Hard 101–170. The draw uses only numbers that 3 darts can finish with Double Out (no bogey numbers). The targets come from a seed in the configuration (`CheckoutClashConfig.targets`). Start and Rematch make a new seed.
- Each round has one target. Each player throws one visit at it with X01 Double Out rules: a checkout ends the visit, a bust ends the visit and the score goes back to the target.
- At the end of the round, the players with the lowest score left get 1 point (equal scores share it), if that score is lower than the target. A checkout gets 1 bonus point.
- After the last round, the players place by points. Equal points share a place. There is no play on.
- The panel above the pad shows the score left in large text and the standard Double Out route. The first column of the grid shows the targets. The result of the last round shows until the first dart of the next round.
- Statistics: checkout % (checkouts ÷ visits), round win %, average score left (lower is better), highest checkout, win %.

### 6.11 Dart Cartographer
- 2 to 8 players. Mode ID `cartographer`. The setup has no options.
- The wedges are the numbers 1 to 20 in board order (`DartboardLayout.order`). The order wraps: 20 is next to 1 and 5.
- A dart in a free wedge gives the player marks: single 1, double 2, triple 3. Each player has their own marks. The first player with 2 marks claims the wedge. A claimed wedge stays with its owner. Darts in a claimed wedge, the bull and misses do nothing.
- Win: the first chain of neighbouring wedges, 4 wedges with 2 players and 3 wedges with 3 or more players. The game ends at once.
- If no player can still make the chain, the game ends. All players then place by the longest chain, then by the number of wedges. Equal players share the place.
- The other places go by the longest chain, then by the number of wedges. There is no play on.
- The game screen shows the board with the claimed wedges in the colour and with the initials of the owner, and a row for each player (chain, wedges, wedges with 1 mark). A claim gives a message and a haptic (`GameEvent.claimed`). The pad highlights the free wedges with a mark and the free neighbours of the own wedges.
- Statistics: wedges per game, darts per wedge (lower is better), average chain, win %.

### 6.12 The Heist (co-operative)
- 1 to 8 players. Mode ID `heist`. 3 to 10 locks (default 5). Alarm limit 10 to 60 (default 25).
- The players are one team. They throw in turn, one visit each.
- Each lock is a target from a seed in the configuration (`HeistConfig.targets`): a number 1 to 20 or the bull. Two locks in sequence never have the same target. Start and Rematch make a new seed.
- A dart in the target of the current lock gives marks: single 1, double 2, triple 3, outer bull 1, bull 2. 3 marks open the lock. Extra marks are lost. The marks stay on the lock for the next player.
- Each dart without a mark adds 1 to the alarm.
- All locks open: the team wins, and all players share 1st place. The alarm reaches its limit: the team loses. The game is completed without a place and without a winner (`DartGame.isFinished` is also true when `isOver` is true).
- The game screen shows the locks in sequence, the alarm as a bar with numbers, a row for each player, and the current lock with its marks above the pad. An open lock gives a message and a haptic (`GameEvent.claimed`). A lost game gives an error haptic.
- History shows "Vault cracked" or "Alarm" in place of the winners.
- Statistics: heists cracked % (in place of the win %), locks open %, lock hit % (darts with a mark ÷ darts). The lock is a known target number. Head-to-head leaves out The Heist (`GameAnalysis.isCoop`).

### 6.13 Double or Nothing
- 1 to 8 players. Mode ID `doubleOrNothing`. 1 to 20 rounds (default 5). Each round, each player throws one visit.
- Dart 1 starts the pot with its face value. A dart 1 that scores 0 ends the visit.
- Before dart 2 and dart 3, the player can tap Bank: the visit ends, and the pot goes onto the total of the player.
- A dart after dart 1 that hits a double or the bull doubles the pot. Any other dart (also the outer bull) loses the pot: the round gives 0, and the visit ends (`GameEvent.bust`).
- When dart 3 doubles the pot, the pot banks automatically.
- After the last round, the players place by total. Equal totals share the place. There is no play on.
- The bank is not a dart. The dart log stores it with the dart before it (`DartThrow.bankedAfter`, schema version 6). The replay calls `bank()` after that dart. Undo removes a bank after the last dart first, then the darts.
- The game screen shows the score grid (the pot in the cell of the current visit) and a panel above the pad with the pot and the Bank button. A bank gives a message and a haptic (`GameEvent.claimed`).
- Statistics: points per round, bank % (visits with a bank ÷ rounds), double hit % (dart 2 and 3), best bank, win %. The darts have no known target.

---

## 7. Statistics

Statistics only use **completed** games. All formulas live in `DartsCore`, each with unit tests and a short doc comment defining it.

### 7.1 Filters (shared by all stats screens)
- **Game type:** X01 per start score (301, 501, …), **X01 combined** (all start scores together), Cricket, Shanghai, Klockan, and **All modes** (for stats that make sense across modes: segment distribution, combinations, bounce-outs, games played).
- **Period:** Today, This week, This month, This year, All time, Custom range.
- **Players:** one player, or compare several.

### 7.2 Definitions
**X01**
- **3-dart average** = points scored ÷ darts thrown × 3. Busted visits score 0; their darts count. Darts before opening (Double/Master In) score 0 and count.
- **First-9 average** = average of the first 9 darts of each leg (or fewer if the leg was shorter).
- **Checkout %** = legs finished ÷ darts thrown at a finish. A "dart at a finish" is a dart thrown when the remaining score can be finished with one dart under the out rule (Double Out: 2–40 even, or 50). Shown only for Double/Master Out games.
- **Highest checkout**, **best leg** (fewest darts), **average darts per leg**.
- **Visit counts:** 60+, 100+, 140+, 180, and highest visit (busted visits excluded). Each count **includes the higher visits** (owner decision, 2026-12-08): "60+" = 60 or more, "100+" = 100 or more, "140+" = 140 or more, "180" = 180. Only complete 3-dart visits that did not bust count. The engine keeps exclusive ranges (60–99, 100–139, 140–179, 180), as the old-app stats do, and adds them for the screens. The Stats tab shows the four counts of each selected player in the "Scoring" card (X01 and All Modes).
- **Busts** count, **legs played / won / win %** (legs the player took part in), **matches played / won / win %** (completed X01 matches).
- **Darts per match** = darts thrown ÷ matches played.
- **Double %** = darts that hit any double (Bull 50 included) ÷ all darts thrown × 100.
- **Triple %** = darts that hit any triple ÷ all darts thrown × 100.
- **Double hit rate per double** (D1–D20, Bull) when shooting at a finish.

**Cricket:** MPR (marks per round = marks ÷ darts × 3), 5/6/7/8/9-mark rounds, hit % on cricket targets, marks per target, win %.

**Shanghai:** average score, best score, number of Shanghais, hit % per number.

**Klockan:** average and best darts to finish, hit % per target, win %.

**All modes (per player):** games played, wins, win %, head-to-head records vs each opponent.

**Segment distribution (all modes, filterable):** hit counts for every segment: Miss, Bounce-out, 1–20, 25, D1–D20, Bull, T1–T20, plus totals per number (e.g. all 19s = S19 + D19 + T19). Also show bounce-out count and bounce-out % per player.

**Visit combinations (all modes, filterable):**
- A *combination* is the set of darts in one visit by one player: 1, 2 or 3 darts, never more. Visits with fewer than 3 darts occur on finishes, busts, or a game ending.
- Combinations are **order-independent** by default: `1, 20, 5` and `20, 5, 1` are the same combination. Display them in a canonical order (highest value first, e.g. `20 · 5 · 1`). Add a toggle "Exact order" that treats different orders as different.
- Segments stay exact: `D20` ≠ `20 + 20`, `T19` ≠ `19`. Miss is shown as `0`, bounce-out as `B`.
- **Visit score** for combinations = the plain sum of the darts' face values (Miss/Bounce = 0, Bull = 50). This ignores mode-specific scoring (busts, Double In, Cricket points), so the same throw always gives the same number in every mode.
- Views:
  1. **Most common combinations:** ranked list (top 20, "Show more") with count and % of the player's visits.
  2. **By score:** a list or grid of every visit score 0–180 that the player has thrown, with how often. Tap a score (e.g. **50**) to see the ranked combinations that produced it, for example `Bull` ×41, `20 · 20 · 10` ×12, `T10 · 20` ×9, `25 · 25` ×6. Include a search field to type a score directly.
  3. Tapping a combination shows when and in which games it happened (most recent first).
- Compare mode shows the top combinations of several players side by side.

### 7.3 Charts (Swift Charts, interactive)
- **Segment distribution** bar chart per player. Tap or drag across bars to select one and see exact values (e.g. "19: 1,204 · D19: 87 · T19: 342 · total 1,633").
- **Average over time** line chart (3-dart avg for X01, MPR for Cricket, etc.), one point per game or aggregated per week/month, with drag-to-inspect.
- Compare mode: multiple players in one chart with a legend.
- Use `chartXSelection` / `chartOverlay` for selection. Animate changes when filters change. Charts must stay smooth with years of data (pre-aggregate in `DartsCore` off the main thread).

---

### 7.4 Legacy stats (old app)

The old app ("Dart räknare – Score Counter App") cannot export its data. The owner reads each player's X01 statistics from screenshots into a JSON file (`docs/LEGACY_STATS_FORMAT.md`). The app imports these numbers as a **per-player baseline** and combines them with its own statistics.

- **Storage:** the model `LegacyPlayerStats` (schema version 2, with a migration). At most one record for each player; a new import replaces the record of that player. The app never makes games or darts from legacy data.
- **Import:** Settings → "Import Old App Stats". The app validates the complete file first (kind, format version, numbers not negative, percentages 0–100, won ≤ played, segment keys). Segment counts that do not sum to the total darts ±2 % give a warning, but the import is permitted. On an error, nothing changes. A preview matches each player of the file to an existing player (same name, case-insensitive) or to a new player.
- **Removal:** Settings → "Remove Old App Stats", for one player or all, with a confirmation.
- **Backup:** the backup file contains the legacy records (optional list `legacyStats`).
- **Deletion of players:** a player with legacy stats cannot be deleted, only archived (as with games).
- **When legacy stats apply:** only with game type "X01 combined" or "All modes" and period "All time", and only if the toggle "Include old app stats" (default on) is on. The screens show the combined numbers like all other statistics, with no separate marks or notes.
- **Combination** (pure functions in `DartsCore`):
  - Counts add: matches and legs played and won, darts, visit ranges, 180s, segment counts, doubles hit, triples hit.
  - Derived legacy counts: doubles hit = round(darts × double % ÷ 100); triples hit = round(darts × triple % ÷ 100); points = round(3-dart average ÷ 3 × darts); checkout attempts = round(legs won ÷ (checkout % ÷ 100)); first-9 darts = 9 × legs played, first-9 points = round(first-9 average ÷ 3 × first-9 darts).
  - Rates and averages come from the combined counts. The app never averages two percentages.
  - Highest visit and highest checkout: the maximum. Best leg: the minimum.
  - Not available from legacy data: combinations, head-to-head, charts over time, double hit rate per double, darts per leg, busts, bounce-outs (the legacy "miss" includes bounce-outs). These use new games only.
- **Segment chart:** single, double and triple only; the legacy counts are part of each bar, with no separate colour.
- **Leaderboard:** for X01, one table for each category (Matches, Legs, Darts, Averages, Visits, Checkout), with players as rows. Tap a column header to sort by that column.

## 8. Screens & navigation

Tab bar with 5 tabs:

1. **Play** – resume cards for in-progress games, then the game mode picker → setup screen (mode options, pick players, drag to reorder, "Start"). Remember the last used settings per mode.
2. **Players** – list, add, rename, choose a colour/emoji avatar, archive/unarchive. Tapping a player opens their personal stats overview.
3. **Stats** – filters at the top, key numbers as cards, charts, combinations (most common + by score), leaderboard per stat.
4. **History** – completed and in-progress games, grouped by date. Detail view: final scoreboard, per-leg breakdown, every visit, delete.
5. **Settings** – default game settings, haptics/sounds, backup export/import, about/version.

---

## 9. Design

The app should look and feel like a first-party Apple app.

- Use **standard SwiftUI components and system styling** (`NavigationStack`, `TabView`, `List`/`Form` with inset grouped style, sheets, `.toolbar`, materials, SF Symbols, system fonts with Dynamic Type, semantic colours). Avoid custom chrome that fights the system, so the app automatically picks up the current iOS design language (including Liquid Glass when built with the iOS 26 SDK).
- One accent colour (pick a fresh, sporty green as default) and per-player avatar colours.
- The game screen is the exception: a focused full-screen layout with a large, legible scoreboard and the input pad. It still uses system fonts, materials, rounded rectangles and SF Symbols.
- Use `.contentTransition(.numericText())` for changing scores, subtle spring animations, and `sensoryFeedback` for haptics.
- Make it accessible: VoiceOver labels on input buttons and scoreboards, sufficient contrast, and no information conveyed by colour alone.
- Add SwiftUI `#Preview`s with sample data for every main view.

---

## 10. Backup

- **Export:** Settings → "Export Backup" creates one versioned JSON file (`darts-backup-YYYY-MM-DD.json`) with all players, games and darts, shared via the share sheet (Files / iCloud Drive / AirDrop).
- **Import:** pick a backup file. Choose **Merge** (adds players/games whose UUIDs don't exist yet) or **Replace all** (strong confirmation). Validate the file fully before changing anything.
- The JSON format has a `formatVersion` and is documented in `docs/BACKUP_FORMAT.md`.
- Round-trip test: export → import into an empty store → identical data.

---

## 11. Out of scope (for now)
Camera/AI scoring, online play, sync between devices, accounts, ads, iPad/Mac layouts, importing stats from the old app (but keep `isImported` in the model so it can be added later).

---

## 12. Working agreement

- Start by creating **`CLAUDE.md`** in the repo root: a concise summary of the architecture, the rules in §6, the stat definitions in §7, the build/test commands, and the non-negotiables below. Keep it up to date when decisions change.
- Move this spec to `docs/SPEC.md` and keep it as the reference.
- `git init` and commit after each completed step with clear messages. Add a sensible `.gitignore` for Xcode.
- **Non-negotiables:**
  1. Never change the bundle identifier.
  2. Never change SwiftData models without a new schema version and migration.
  3. Game rules and statistics live in `DartsCore` and have tests. `swift test` must pass before every commit.
  4. The app must build without warnings for the iOS Simulator (`xcodebuild … build`).
  5. No third-party dependencies, no network code.
- Run the app logic in tests and the UI in the Simulator. The owner tests on the real phone after each phase.
- After each phase: stop, summarise what was built, list anything you were unsure about, and wait for the owner to test and say "continue".

### Phases
0. **Setup:** inspect the existing Xcode project and installed Xcode/Swift versions, create the `DartsCore` package and link it, create `CLAUDE.md`, `docs/SPEC.md`, git. Make no app features yet.
1. **Core + X01 engine:** dart/segment types, X01 engine (all in/out modes, busts, legs/sets, rotation), checkout table, full unit tests.
2. **Playable X01:** SwiftData schema V1, players, X01 setup + game screen + result screen, autosave, undo, resume, keep-awake, haptics. → **Owner tests on the phone.**
3. **History + backup:** history list/detail, delete, export/import.
4. **Cricket, Shanghai, Klockan:** engines with tests, then their setup and game screens.
5. **Statistics:** stats engine with tests (including combinations and by-score lookups), Stats tab, player stats, filters, interactive charts.
6. **Polish:** animations, accessibility pass, empty states, app icon placeholder, performance check with a generated dataset of ~2 years of daily games.
