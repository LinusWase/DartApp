# Legacy stats file format

This document describes the file that imports X01 statistics from the old app ("Dart räknare – Score Counter App"). The old app cannot export its data, so the owner writes the numbers into this file from screenshots. SPEC §7.4 describes how the app uses the numbers.

## File

- One JSON file, UTF-8. The app reads it in Settings → "Import Old App Stats".
- The code is in `Packages/DartsCore/Sources/DartsCore/Legacy/`.
- The file contains personal data (player names). Do not commit it to the repository.

## Top level

| Key | Type | Description |
|---|---|---|
| `formatVersion` | integer | Must be 1. |
| `kind` | string | Must be `legacyStats`. |
| `source` | string | The name of the old app. Only for information. |
| `capturedAt` | string | The date of the screenshots, `YYYY-MM-DD`. |
| `gameScope` | string | Must be `x01Combined`: the numbers are for all X01 start scores together. |
| `notes` | string or absent | Free text. |
| `players` | array of player | One entry for each player. Each name only one time. |

## Player

| Key | Type | Description |
|---|---|---|
| `name` | string | The name in the old app. The import matches it to a player (case-insensitive) or makes a new player. |
| `matches.played`, `matches.won` | integer | Completed X01 matches. `won` ≤ `played`. |
| `legs.played`, `legs.won` | integer | Legs that the player took part in. `won` ≤ `played`. |
| `darts.total` | integer | All darts thrown. |
| `darts.averagePerMatch` | number | Darts ÷ matches. Only for information (the app calculates it). |
| `darts.doublePercent` | number | Darts that hit any double (Bull 50 included) ÷ all darts × 100. 0 to 100. |
| `darts.triplePercent` | number | Darts that hit any triple ÷ all darts × 100. 0 to 100. |
| `averages.threeDart` | number | The 3-dart average. |
| `averages.first9` | number | The first-9 average. |
| `visits.highest` | integer | The highest visit. 0 to 180. |
| `visits.range60to99` | integer | Visits with 60 to 99 points. |
| `visits.range100to139` | integer | Visits with 100 to 139 points. |
| `visits.range140to179` | integer | Visits with 140 to 179 points. |
| `visits.count180` | integer | Visits with 180 points. |
| `checkout.highest` | integer | The highest checkout. 0 to 170. |
| `checkout.bestLegDarts` | integer or absent | The fewest darts in a won leg. Absent if the player won no leg. |
| `checkout.percent` | number | Legs won ÷ darts at a finish × 100. 0 to 100. Must be more than 0 if legs were won. |
| `segments.isEstimated` | boolean | True if the counts are estimates (read from bar charts). |
| `segments.counts` | object | Hits for each segment. A missing key means 0. |

## Segment keys

| Key | Segment |
|---|---|
| `miss` | Miss. The old app did not separate bounce-outs, so this count includes them. |
| `S1` … `S20` | Single 1 to 20 |
| `S25` | Outer bull (25) |
| `D1` … `D20` | Double 1 to 20 |
| `D25` | Bull (50) |
| `T1` … `T20` | Triple 1 to 20 |

## Example

```json
{
  "formatVersion": 1,
  "kind": "legacyStats",
  "source": "Dart räknare – Score Counter App (App Store id1511427031)",
  "capturedAt": "2026-12-02",
  "gameScope": "x01Combined",
  "notes": "Segment counts are estimated from bar charts.",
  "players": [
    {
      "name": "Anna",
      "matches":  { "played": 20, "won": 8 },
      "legs":     { "played": 60, "won": 25 },
      "darts":    { "total": 1500, "averagePerMatch": 75.0, "doublePercent": 3.0, "triplePercent": 8.0 },
      "averages": { "threeDart": 35.5, "first9": 38.2 },
      "visits":   { "highest": 140, "range60to99": 40, "range100to139": 5, "range140to179": 1, "count180": 0 },
      "checkout": { "highest": 96, "bestLegDarts": 15, "percent": 12.5 },
      "segments": { "isEstimated": true, "counts": { "miss": 150, "S20": 300, "T20": 40, "D20": 10, "D25": 2 } }
    }
  ]
}
```

## Validation

The app examines the complete file before it changes data. If a check fails, the import stops and nothing changes.

1. `kind` is `legacyStats`, `formatVersion` is 1 and `gameScope` is `x01Combined`.
2. Each player has a name, and no name occurs two times (case-insensitive).
3. No number is negative. The percentages are from 0 to 100. The highest visit is not more than 180, and the highest checkout is not more than 170.
4. `won` is not more than `played` for matches and legs.
5. If legs were won, `checkout.percent` is more than 0.
6. All segment keys are known.

If the segment counts do not sum to `darts.total` ±2 %, the preview shows a warning. The import is still permitted, because the counts are estimates.
