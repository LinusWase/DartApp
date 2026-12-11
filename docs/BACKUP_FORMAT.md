# Backup file format

This document describes the backup file of the Darts app. The format version is 1.

## File

- The app writes one JSON file: `darts-backup-YYYY-MM-DD.json`. The date is the local date of the export.
- The encoding is UTF-8. The JSON is compact (no line breaks). The keys are sorted.
- The code is in `Packages/DartsCore/Sources/DartsCore/Backup/` (`BackupFile`, `BackupValidator`) and `Darts/Persistence/BackupService.swift`.

## Legacy record

| Key | Type | Description |
|---|---|---|
| `id` | UUID string | The unique ID of the record. |
| `playerID` | UUID string | The player. Must be in `players`. At most one record for each player. |
| `legacyName` | string | The name in the old app. |
| `source` | string | The name of the old app. |
| `capturedAt` | string | The date of the screenshots, `YYYY-MM-DD`. |
| `importedAt` | date | The time of the import. |
| `stats` | object | The numbers, with the keys `matches`, `legs`, `darts`, `averages`, `visits`, `checkout` and `segments` as in `docs/LEGACY_STATS_FORMAT.md`. |

## Dates

Each date is a number: the seconds since 2001-01-01 00:00:00 UTC (the Apple reference date). The number has a fraction. This format keeps each date exactly in a round trip.

Example: `812345678.987654` is 2026-09-29 03:34:38.988 UTC.

## Top level

| Key | Type | Description |
|---|---|---|
| `formatVersion` | integer | The version of the format. Version 1 is the current version. |
| `exportedAt` | date | The time of the export. |
| `appVersion` | string | The app version that wrote the file, for example `1.0 (1)`. Only for information. |
| `players` | array of player | All players, also archived players. |
| `games` | array of game | All games, completed and in progress. |
| `legacyStats` | array of legacy record, or absent | The imported statistics of the old app (SPEC §7.4). An empty list means: no old-app stats. Files from before this feature do not have the key. |
| `tournaments` | array of tournament, or absent | The knockout tournaments (SPEC §6.6). Files from before this feature do not have the key. |

## Player

| Key | Type | Description |
|---|---|---|
| `id` | UUID string | The unique ID of the player. |
| `name` | string | The name. It must not be empty. |
| `colorName` | string | The avatar colour: `red`, `orange`, `yellow`, `green`, `mint`, `teal`, `cyan`, `blue`, `indigo`, `purple`, `pink` or `brown`. The app shows an unknown value as blue. |
| `emoji` | string or absent | An optional emoji for the avatar. |
| `createdAt` | date | The time when the player was added. |
| `isArchived` | boolean | True if the player is archived. |
| `checkoutStyle` | string or absent | The X01 checkout style: `standard`, `learned` or `chosen`. Absent (files from before the feature) means `learned`. |
| `scoringNumber` | integer or absent | The scoring number for the style `chosen`, 1 to 20. Absent means 20. |
| `favouriteDouble` | integer or absent | The favourite double for the style `chosen`: 1 to 20, or 25 for the bull. Absent means none. |
| `usualScoringTarget` | string or absent | The segment that the player usually aims at to score in X01: a segment code that scores (for example `T20`). Absent means not set. |

## Game

| Key | Type | Description |
|---|---|---|
| `id` | UUID string | The unique ID of the game. |
| `mode` | string | The game mode: `x01`, `cricket`, `shanghai`, `klockan`, `treben`, `colours`, `showdown`, `checkoutClash`, `cartographer`, `heist`, `doubleOrNothing`, or a training mode: `drill`, `checkoutTrainer` or `scoringDrill`. |
| `config` | object | The configuration of the mode. See the configuration sections. |
| `playerIDs` | array of UUID strings | 1 to 8 different players, in throw order. Each ID must be in `players`. |
| `status` | string | `inProgress` or `completed`. |
| `createdAt` | date | The start of the game. |
| `updatedAt` | date | The time of the last change. |
| `completedAt` | date or absent | The time of the winning dart. |
| `winnerIDs` | array of UUID strings | The players in 1st place. Empty for a game in progress. More than one for a shared win. For Klockan, the order is by darts used (fewest first). |
| `isImported` | boolean | Reserved for a future import of old statistics. |
| `darts` | array of dart | The dart log, in throw order. |
| `tournament` | tournament match, or absent | The tournament match of the game. Absent for a normal game. |

## Tournament match

| Key | Type | Description |
|---|---|---|
| `tournamentID` | UUID string | The tournament. It must be in `tournaments`. |
| `round` | integer | The round, 0 is the first round. |
| `match` | integer | The index of the match in its round, from the top of the bracket. |

## Tournament

| Key | Type | Description |
|---|---|---|
| `id` | UUID string | The unique ID of the tournament. |
| `name` | string | The name. |
| `config` | object | `x01`: an X01 configuration (start score, in and out rule; no `startScores`; `format` must be present, but the app does not use it). `rounds`: one legs target for each round, from the first round to the final (2 rounds for 3–4 players, 3 rounds for 5–8 players). |
| `playerIDs` | array of UUID strings | 3 to 8 different players, in seed order. Each ID must be in `players`. |
| `createdAt` | date | The time when the tournament was made. |
| `completedAt` | date or absent | The time when the final was won. |
| `winnerID` | UUID string or absent | The champion. |

## Dart

| Key | Type | Description |
|---|---|---|
| `id` | UUID string | The unique ID of the dart. |
| `playerID` | UUID string | The player who threw the dart. |
| `sequence` | integer | The position in the dart log: 0, 1, 2, and so on, with no gaps. |
| `setIndex` | integer | The set, from 0. Always 0 without sets and in modes other than X01. |
| `legIndex` | integer | The leg in the set, from 0. Always 0 in modes other than X01. |
| `visitIndex` | integer | The round in the leg, from 0. |
| `dartInVisit` | integer | The dart in the visit: 0, 1 or 2. |
| `segment` | string | The segment code. See "Segment codes". |
| `timestamp` | date | The time when the dart was entered. |
| `suggestedTarget` | string or absent | X01 and the checkout trainer only: the next dart of the checkout route that the game screen showed before this dart, as a segment code that scores. Absent when no route showed, and for darts from before the feature. |
| `banked` | boolean or absent | Double or Nothing only: `true` when the player banked the pot after this dart. Absent for all other darts. |

## Segment codes

| Code | Segment | Score |
|---|---|---|
| `M` | Miss (outside the scoring area) | 0 |
| `BO` | Bounce-out | 0 |
| `S1` … `S20` | Single 1 to 20 | 1 to 20 |
| `D1` … `D20` | Double 1 to 20 | 2 to 40 |
| `T1` … `T20` | Triple 1 to 20 | 3 to 60 |
| `S25` | Outer bull | 25 |
| `D25` | Bull (counts as a double) | 50 |

## X01 configuration

| Key | Type | Description |
|---|---|---|
| `startScore` | integer | 2 to 9999. |
| `inRule` | string | `straight`, `double` or `master`. |
| `outRule` | string | `straight`, `double` or `master`. |
| `format.legs` | object | `{"kind": "firstTo" or "bestOf", "count": N}`. With `bestOf`, N must be odd. |
| `format.sets` | object or absent | The same structure as `format.legs`. Absent for a match without sets. |
| `startScores` | array of integers or absent | The handicap: the start score of each player in the order of `playerIDs`, each 2 to 9999. Absent when all players start with `startScore`. |

## Cricket configuration

| Key | Type | Description |
|---|---|---|
| `cutThroat` | boolean | True for cut-throat scoring. |
| `roundLimit` | integer or absent | 5 to 99 rounds. Absent for no limit. |

## Shanghai configuration

| Key | Type | Description |
|---|---|---|
| `rounds` | integer | 1 to 20. Round N targets number N. |

## Klockan configuration

| Key | Type | Description |
|---|---|---|
| `variant` | string | `standard`, `skip`, `doublesOnly` or `triplesOnly`. |
| `innerBullOnly` | boolean or absent | True if only the bull (50) finishes. Absent means false. |

## Treben configuration

| Key | Type | Description |
|---|---|---|
| `lives` | integer | 1 to 9. The lives of each player at the start. |
| `equalIsEnoughFrom100` | boolean | True if an equal score keeps the life when the score to beat is 100 or more (Swedish rules). |
| `variant` | string or absent | `lives` or `kingOfTheHill`. Absent means `lives`. |
| `pointsToWin` | integer or absent | 1 to 20. The points that win King of the Hill. Absent means 5. |

## Colours configuration

| Key | Type | Description |
|---|---|---|
| `rounds` | integer | 1 to 20. |
| `seed` | integer | 0 to 4294967295. The seed of the colour draw (`ColoursConfig.colours`). The same seed always gives the same colours. |

## Showdown configuration

| Key | Type | Description |
|---|---|---|
| `seed` | integer | 0 to 4294967295. The seed of the twist draw (`ShowdownConfig.twist(round:)`). The same seed always gives the same twists. |

## Checkout Clash configuration

| Key | Type | Description |
|---|---|---|
| `rounds` | integer | 1 to 20. |
| `level` | string | `easy` (targets 2 to 60), `normal` (61 to 100) or `hard` (101 to 170). |
| `seed` | integer | 0 to 4294967295. The seed of the target draw (`CheckoutClashConfig.targets`). The same seed always gives the same targets. |

## Dart Cartographer configuration

An empty object (`{}`). The game has no options.

## Heist configuration

| Key | Type | Description |
|---|---|---|
| `locks` | integer | 3 to 10. |
| `alarm` | integer | 10 to 60. The darts without a mark that set off the alarm. |
| `seed` | integer | 0 to 4294967295. The seed of the lock draw (`HeistConfig.targets`). The same seed always gives the same locks. |

A lost Heist game is completed with an empty `winnerIDs` list.

## Double or Nothing configuration

| Key | Type | Description |
|---|---|---|
| `rounds` | integer | 1 to 20. |

## Drill configuration

A drill is the daily challenge, target practice or the three-dart challenge. The player throws `dartsPerTarget` darts at each target, in sequence.

| Key | Type | Description |
|---|---|---|
| `kind` | string | `daily`, `targetPractice` or `threeDart`. |
| `targets` | array of strings | 1 to 60 segment codes that score (not `M` or `BO`). |
| `dartsPerTarget` | integer | 1 to 30. All targets together have at most 90 darts. |
| `challengeID` | string or absent | The daily challenge: `doubles`, `triples`, `bull`, `clock-doubles`, `big-three` or `mixed`. |
| `day` | integer or absent | The day of the daily challenge, as year × 10000 + month × 100 + day (for example `20261203`). |
| `difficulty` | string or absent | The three-dart challenge: `easy`, `medium` or `hard`. |

## Checkout trainer configuration

Each number is an X01 leg with the out rule. The attempt ends at the finish or at the dart limit. The darts of number N have `legIndex` N − 1 (from 0), and `visitIndex` counts the visits of that number.

| Key | Type | Description |
|---|---|---|
| `numbers` | array of integers | 1 to 30 numbers. Each number must be 2 or more and must be possible to finish with the dart limit and the out rule. |
| `dartLimit` | integer | 1 to 30 darts for each number. The app uses 3, 6 or 9. |
| `outRule` | string | `straight`, `double` or `master`. |
| `difficulty` | string or absent | `easy`, `medium` or `hard`. Absent for "My Weakest Range". |

## Scoring drill configuration

| Key | Type | Description |
|---|---|---|
| `visits` | integer | 3 to 30 visits. |
| `targetAverage` | number | 1 to 180. The 3-dart average to beat. |

## Validation

The app examines the complete file before it changes data. If one check fails, the import stops and the data does not change. The app makes these checks:

1. `formatVersion` is 1. (Version 1 files from before Cricket, Shanghai and Klockan contain only `x01` games. The format did not change.)
2. All player IDs, game IDs and dart IDs are unique in the file.
3. Each player has a name. The checkout keys, if present, have permitted values.
4. Each game has a known mode, a valid configuration, a known status and 1 to 8 different players from the file.
5. The darts of each game have the sequence 0, 1, 2, … and known segment codes. Each code must have the exact form in the table (for example `S5`, not `S05`).
6. The app replays each game with the rules engine. The player and the position of each dart must agree with the engine. No dart can come after the end of the match. A dart with `banked` must come at a point where the rules permit a bank.
7. A completed game must have the stored winners in 1st place and must have `completedAt`. A game in progress must not have a 1st place and must not have `completedAt`.
8. A completed game can have darts after the dart that decided 1st place. These darts are the play on for the next places. The app replays them with the rules engine.
9. Each tournament has 3 to 8 different players from the file and a valid configuration for that number of players.
10. Each game with `tournament` is an X01 game with the rules of its round. It has the 2 players of its match, and the match must be playable when the completed matches of the earlier rounds are known. A match has at most one game.
11. The `winnerID` and `completedAt` of a tournament agree with the winner of the final.

## Old-app stats in an import

- **Merge**: the app adds a legacy record only for a player who has no old-app stats on the iPhone.
- **Replace all**: the app replaces all old-app stats with the records of the file. If the file has no `legacyStats` key (a backup from an older app version), the app keeps the old-app stats on the iPhone.
- An older app version that does not know `legacyStats` ignores the key. The format version stays 1, because the key is optional.

## Tournaments in an import

- **Merge**: the app adds the tournaments whose IDs are not on the iPhone, and the new games with their tournament match. Then it links the games of the file that are already on the iPhone, and it makes each bracket agree: a game whose match already has a game, or is not playable, becomes a normal game. The champion updates.
- **Replace all**: the app deletes all tournaments, then adds the tournaments of the file.
- An older app version ignores the `tournaments` key and the `tournament` key of a game. It imports the matches as normal X01 games.

## Banks in an import

- The `banked` key is optional, so the format version stays 1. An app version without Double or Nothing stops the import of a file with a `doubleOrNothing` game (unknown mode).

## Import

The user selects one of two modes:

- **Merge**: The app adds the players and games whose IDs are not on the iPhone. The app keeps all data on the iPhone. If a new game contains a dart ID that is already on the iPhone, the import stops.
- **Replace all**: The app deletes all players, games and darts on the iPhone. Then it adds the content of the file. The user must type `REPLACE` to confirm.

The app saves an import in one step. If the save fails, the data does not change.

## Changes to the format

If a later app version changes the format, it will increase `formatVersion`. The app reads all earlier versions. The app does not read a file with a higher version.

## CSV tables

Settings → Backup → "Export CSV Tables" writes 4 files for a spreadsheet. The app cannot import them. Use the JSON backup to keep the data.

The files follow RFC 4180: comma separated, CRLF line ends, and quotes around a field with a comma, a quote or a line break. Dates are ISO 8601 with the offset of the iPhone. Sets, legs, visits and darts count from 1. `CSVExport` (DartsCore) makes the tables.

| File | One row for | Columns |
|---|---|---|
| `games.csv` | each game | `game_id`, `mode`, `status`, `started`, `completed`, `players` (throw order, " / " between names), `winners`, `darts`, `tournament_id` |
| `legs.csv` | each player and X01 leg | `game_id`, `game_date`, `start_score` (the handicap start score, if the game has one), `set`, `leg`, `player`, `darts`, `points`, `average`, `won` (1 or 0) |
| `visits.csv` | each visit | `game_id`, `game_date`, `mode`, `player`, `set`, `leg`, `visit`, `darts` (segment codes), `dart_count`, `face_total`, `x01_points` (X01 rules, 0 for a bust; empty for other modes), `bust` (X01: 1 or 0) |
| `darts.csv` | each dart | `game_id`, `game_date`, `mode`, `player`, `set`, `leg`, `visit`, `dart`, `segment` (code), `score` (face value), `suggested_target`, `time`, `banked` (1 when the player banked after the dart, else empty) |

`game_date` is the completion time, or the start time of a game in progress. In modes other than X01, `visit` is the round.
