# UX audit (step 1)

Date: 2026-12-02. App version: commit `6cce8c3`. Device: iPhone 17 Simulator, iOS 27.2.

This audit examines every screen against the guidelines in `UX_IMPROVEMENTS_PROMPT.md` (§1–§11). Each finding gives the screen, the problem, the guideline, the proposed fix, the impact (High, Medium, Low) and the effort (S, M, L).

## Method

- The UI test `ScreenshotTourUITests/testUXAuditTour` visits each screen with the sample data (`-uiTestingSampleData`, in-memory store) and saves a screenshot of each screen.
- The screenshots are in `docs/ux-screenshots/before/`. The prefix `light-` is light mode, `dark-` is dark mode, and `large-` is the largest accessibility text size (`AccessibilityXXXL`) in light mode.
- The UI test takes the screenshots with `XCUIScreen` instead of `xcrun simctl io booted screenshot`. The result is the same image of the simulator screen, and the test can repeat the tour exactly in step 3.
- Reduce Motion does not change a still screenshot. The audit examines Reduce Motion in the code instead (finding A3).
- The tap counts come from the code and the tour. A "tap" is one touch on the screen. Scrolls are given separately.

## Summary

The app is already close to a first-party look: it uses `TabView`, `NavigationStack`, `List`/`Form`, sheets, confirmation dialogs, swipe actions, SF Symbols, `ContentUnavailableView` and system text styles. Game input is fast (1 tap for a single, 2 taps for a double or triple, 1 tap for undo), and a game in progress resumes with 1 tap.

The largest gaps are on the game screen, where the group looks at the phone from 2–3 m:

1. The remaining score of the active player is only 40 pt, and the other players show 30 pt. From a distance, the difference between the active player and the others is small.
2. A bust and an undo show only small text in the row of the player. There is no banner and no toast.
3. There is no clear "Next: Erik" signal at a turn change.

The second gap is how fast a game starts: there is no Rematch and no Quick Start on the Play tab. The third gap is the Stats tab: the filters use 3–4 full rows at the top, the X01 dashboard starts with 10 key numbers, and there is no change against the previous period.

## Findings

Impact: High = affects each game or each visit; Medium = affects a frequent task; Low = rare or cosmetic. Effort: S = less than half a day; M = about one day; L = more than one day.

### Game screen (all modes)

| # | Screen | Problem | Guideline | Proposed fix | Impact | Effort |
|---|---|---|---|---|---|---|
| G1 | X01 game (`05`–`08`) | The remaining score of the active player is 40 pt (`X01ScoreboardRow.activeScoreSize`), the other players are 30 pt. The checkout capsules are `.title3` (about 20 pt). From 2–3 m, the score is not the clear largest element, and the active row is hard to find. | §2 Glanceable: active score ~80–100 pt, bold, rounded. Checkout second. | Add a "hero" area for the active player above the pad: name + remaining score at about 88 pt (scaled, capped), with the checkout route directly below it in large capsules. Make the scoreboard rows of the other players compact (name, remaining, legs, last visit). | High | M |
| G2 | X01 game (`07`) | A bust shows only the word "BUST" in caption size in the row of the player, after the turn moved on. There is an error haptic and a VoiceOver announcement, but nothing large on screen. | §2 Clear state changes: red banner "BUST – back to 87", text + colour + haptic. | Show a red, non-blocking banner "Bust – Anna back to 101" above the pad for about 2 s. Reserve its space so that nothing moves. Keep the haptic and the announcement. | High | S |
| G3 | All game screens | Undo gives no visible message. The user must read the scoreboard to see what was removed. | §2 Speed: toast "Undid T20 · Anna" after undo. | Show a short toast "Undid T20 · Anna" in the reserved banner space. Announce it to VoiceOver. | High | S |
| G4 | All game screens (`08`, `13`, `15`, `17`) | A turn change only moves the highlight and scrolls the list. There is no text that says who throws next. | §2 Turn change: "Next: Emil", never ambiguous. | When the turn changes, show "Next: Erik" with the avatar in the banner space for about 1.5 s (fade if Reduce Motion is on). The hero area (G1) always shows the name of the active player. | High | S |
| G5 | X01 game | The three dart slots and the visit total of the active player are in the scoreboard row, in caption size, often far from the pad. The other modes already show a `VisitStrip` above the pad. | §2 Glanceable: the visit slots and total sit right above the pad. | Use the `VisitStrip` above the pad in X01 too (part of the hero area in G1). Keep the last visit of the other players in their rows. | Medium | S |
| G6 | All game screens (`06`) | DOUBLE/TRIPLE are clear on the pad (filled key, `D`/`T` prefix, tinted keys). But there is no "Double"/"Triple" label near the visit slots. | §2 Modifier state: also a small label near the visit slots. | Add a small "Double"/"Triple" capsule in the `VisitStrip` while the modifier is on. This needs the modifier state out of `InputPadView` (a binding). | Low | S |
| G7 | All game screens | The pad keys are 54 pt high with 6 pt spacing. | §2 Target size: ≥ 56 pt keys. | Change `keyHeight` to 56 pt. The pad stays in the same place in all modes. | Low | S |
| G8 | All game screens | Undo is in the bottom row, directly next to TRIPLE, the most-used modifier. It is red with an icon, but it has no text label, and a slip from TRIPLE hits it. | §2 Put Undo far from the most-used keys, with a distinct colour and icon. | Keep Undo in the bottom-right corner (the position stays the same), but add a larger gap before it and the label "Undo" under the icon. Alternative: swap with "0" (Miss) so that Undo is in the bottom-left corner, away from TRIPLE. To be decided. | Medium | S |
| G9 | All game screens | When the checkout banner or the leg-won banner appears or disappears, the area above the pad grows or shrinks. The pad itself does not move (it is at the bottom), but the scoreboard jumps. | §2 Never move the keys; reserve space for checkout text and banners. | Give the accessory area above the pad a fixed height, and show the checkout, bust, undo and next-player messages inside it. | Medium | S |
| G10 | Leave dialog (`09`) | The leave dialog is a confirmation dialog. Discard needs a second alert with a general text ("The game and all its darts will be deleted."). | §2 Prevent accidental exits: Save & Exit default, Discard separated, specific text "Discard this 501 game? 14 darts will be lost." | Keep the dialog (it is the system pattern and it is already separated). Change the discard text to name the game and the dart count. | Low | S |
| G11 | All game screens | A match win uses a heavy impact haptic. | §6 Haptics: success for leg and match won. | Use `.success` for the match win too. | Low | S |
| G12 | All game screens | Each dart calls `context.save()` on the main thread. The measured state update is fast (replay of 357 darts 0.007 s), but the save time on the phone is not measured. | §2 Speed: no fetch, save or replay may block the main thread on a key tap. | Measure the tap-to-render time with signposts in Instruments on the phone. If a save takes more than about 16 ms, move the save to the end of the frame (the state updates first). No change if the time is low. | Medium | S |
| G13 | Large text (`large-05`…) | The pad stops at `xxxLarge`. The scoreboard, the header and the result screen scale without a limit. | §7 Cap the scoreboard and the pad at `accessibility2`. | Cap the whole game screen (scoreboard and pad) at `.accessibility2`. Let the pad keep its fixed key size. | Medium | S |
| G14 | Result screen (`11`) | The result screen is clear. "Undo Last Dart" is a large red button right under "End Game". Undo after a win is useful, but it is close to the primary action. | §2 Undo far from the most-used keys. | Move "Undo Last Dart" to the toolbar of the result screen (top-left, beside the close button) or make it a smaller borderless button. | Low | S |

### Play tab and setup

| # | Screen | Problem | Guideline | Proposed fix | Impact | Effort |
|---|---|---|---|---|---|---|
| P1 | Play (`01`, `10`) | There is no Rematch. After a game, the user goes Play → mode → Start (with the remembered players). The first player does not rotate. | §3 Rematch: last game's mode, settings and players in one tap, rotating who starts. | Add a "Rematch" card under Resume: the mode, the settings and the players of the last completed game, with the first player rotated by one. One tap starts the game. Also add "Rematch" to the result screen. The data comes from the last `Game` (config + `playerIDs`). No model change. | High | M |
| P2 | Play | There are no Quick Start buttons for the configurations that the group plays most. | §3 Quick start: 2–3 most played configurations, learned from history. | Add up to 3 "Quick Start" chips (for example "301 · Double Out") from the most played configurations of the last 30 days. A tap opens the setup with that configuration and the remembered players, ready to start. | Medium | M |
| P3 | X01 setup (`02`, `04`) | All options show at once: start score, In, Out, Legs (segmented + stepper), Play sets. The players come after them, so with 3+ players the user must scroll. | §3 Progressive disclosure: start score and players by default, the rest under "More Options". | Show start score and players first. Put In/Out, Legs/Sets under a "More Options" `DisclosureGroup` with a one-line summary ("Straight In · Double Out · First to 1 leg"). Do the same for the round limit (Cricket) and the variants (Klockan). | Medium | S |
| P4 | Setup, all modes | "Add Players" lists the players in creation order. | §3 Players: recent and frequent players first. | Sort the available players by the number of games in the last 30 days, then by name. | Medium | S |
| P5 | Setup, all modes | The Start button says only "Start". A summary line above it gives the configuration, but not the player count. | §3 Start button with a summary label ("Start 301 · 3 players"). | Change the label to "Start 301 · 3 Players" (from the summary) and make the button 50 pt high. Keep it at the bottom. | Low | S |
| P6 | Setup, all modes | "New Player…" opens a full sheet. | §3 Add a new player inline without leaving setup. | Keep the sheet (it is a short, self-contained task, §4), but select the new player at once after Save. | Low | S |
| P7 | Play, first launch | The first-run card "Add the players first" works, but the button opens the full editor sheet, and the modes show below it with no players. | §9 First launch: "Add players to start", with inline add. | Keep the card and select new players automatically in the next setup. No other change. | Low | S |

### History

| # | Screen | Problem | Guideline | Proposed fix | Impact | Effort |
|---|---|---|---|---|---|---|
| H1 | History (`19`) | The delete confirmation is general: "Delete this game?" and "The game and all its darts will be deleted." | §8 Specific confirmation: "Delete 501 match from 2 Dec (Linus vs Pontus)?", button "Delete Match". | Name the game, the date and the players in the title. Name the button "Delete Match" (see the glossary, T1). | Medium | S |
| H2 | History detail (`20`, `21`) | The X01 detail shows the visits of all legs in one long list. With many legs, the list is long. | §4 Push navigation for drill-down: game → leg → visits. | Show the leg list in the detail, and push a leg screen with its visits. Keep it as one list for a match with one leg. | Low | M |
| H3 | History | The empty state has no action button. | §9 Empty state with a direct action: "No games yet → Start a Game". | Add a "Start a Game" button that selects the Play tab. | Low | S |
| H4 | History | A deleted game cannot be restored. | §8 Undo toasts after deleting where feasible. | Not proposed: a restore needs a copy of the game and its darts. The confirmation stays. | Low | L |

### Players

| # | Screen | Problem | Guideline | Proposed fix | Impact | Effort |
|---|---|---|---|---|---|---|
| L1 | Player editor (`24`) | The name must not be empty, but two players can have the same name. There is no inline message. | §8 Validate input: non-empty, unique, trimmed, inline messages. | Show an inline message under the name field ("Anna already exists") and disable Save while the name is not unique (ignore case). | Medium | S |
| L2 | Players (`22`) | "Delete Anna?" has no message, and the button is "Delete Player". Archive has no confirmation (it is reversible). | §8 Specific confirmation text. | Add a message: "Anna has no games. You cannot undo this." Keep archive without a confirmation, because Unarchive reverses it. | Low | S |
| L3 | Avatars (all screens) | Yellow, mint and cyan avatars show white initials. The contrast is below 4.5:1 in light mode. | §7 Contrast ≥ 4.5:1; check player colours against both backgrounds. | Use black initials on the light colours (yellow, mint, cyan, and orange if needed). The emoji and initials stay the second cue. | Medium | S |

### Stats

| # | Screen | Problem | Guideline | Proposed fix | Impact | Effort |
|---|---|---|---|---|---|---|
| S1 | Stats (`25`, `26`) | The filters (Game, Period, Old app stats, Players) use 3–5 full rows at the top of the screen. The numbers start below the fold at large text sizes. | §5 Filters as a compact summary ("X01 combined · All time · Linus") that opens a sheet. Show when old-app stats are included. | Replace the filter section with one summary row ("X01 (all) · All Time · 4 Players · incl. old app stats") that opens a filter sheet with grabber. Use the same row on the player statistics. | Medium | M |
| S2 | Stats X01 (`26`) | The X01 dashboard shows 10 key number cards. There is no change against the previous period. | §5 3–4 key numbers as cards with the change against the previous period. | Show 4 cards (X01: 3-Dart Average, Checkout %, Match Win %, Darts per Match). Move the others to "All Statistics". With a period filter, show the change against the previous period of the same length (for example "▲ 2.1"). The calculation uses the existing `StatsEngine` with a second filter. No formula change. | Medium | M |
| S3 | Stats (all) | While the report loads, the dashboard shows a `ProgressView` (spinner), and a second spinner at the top while the store loads. | §5 Show the layout with `.redacted(reason: .placeholder)` instead of spinners. | Show the dashboard layout with placeholder values and `.redacted(reason: .placeholder)`. | Low | S |
| S4 | Stats charts (`27`) | The chart headers are "3-Dart Average over Time" and "Segment Distribution". They do not state a takeaway. The timeline has no y-axis unit label. | §5 Every chart has a title that states the takeaway, with axis labels and units. | Use a takeaway title, for example "3-Dart Average: 42.3, up 1.2 this month", and add axis labels. Add `accessibilityLabel`/`accessibilityValue` to the marks for VoiceOver and the audio graph. | Low | S |
| S5 | Stats | The all-time 3-dart average of a player needs the Game filter to change to X01, because "All Modes" does not show it. The filter resets each time the tab opens. | §10 ≤ 3 taps; §3 remember the last choices. | Remember the last filter of the Stats tab (game type and period) in `@AppStorage`. | Medium | S |
| S6 | Leaderboard (`33`) | The tables sort by a tap on a header. The leader is not highlighted. | §5 Highlight the current leader; truncate long names. | Make the first row bold with the accent colour, and truncate names in the middle (`.truncationMode(.middle)`). | Low | S |

### Navigation, terminology and accessibility

| # | Screen | Problem | Guideline | Proposed fix | Impact | Effort |
|---|---|---|---|---|---|---|
| T1 | All screens | The terms change between screens: "game" and "match" (History "Delete this game?", Stats "Matches Played" and "Games"), "Round" (game header) and "visit" (history, stats). | §4 Consistent terms: Match, Leg, Set, Visit, Dart, Checkout, Bust. Write a glossary into `CLAUDE.md`. | Add the glossary to `CLAUDE.md`. Use "Match" for an X01 match and "Game" for the other modes (or "Game" for all, with "Match" only in X01 statistics: to be decided). Keep "Round" in Cricket, Shanghai and Klockan, where a round is the rule. Use "Visit" in X01. | Medium | S |
| T2 | Setup, Stats | Some labels use sentence case: "Random order", "Play sets", "Round limit", "Exact order", "Include old app stats", "Finish on inner bull only". | §4 Title Case for buttons and titles. | Apple's own apps use Title Case for toggles and buttons. Change these labels to Title Case. Keep footers and messages in sentence case. Update the UI tests. | Low | S |
| A1 | All screens | No view reads Reduce Motion. The checkout and leg-won banners move in from an edge, and the list scrolls with animation. | §7 Respect Reduce Motion (fades instead of movement). | Read `accessibilityReduceMotion` and use `.opacity` transitions when it is on. | Medium | S |
| A2 | All screens | No view reads Increase Contrast or Reduce Transparency. The pad uses `.fill.secondary` and the key tints use 16 % opacity. | §7 Respect Increase Contrast and Reduce Transparency. | With Increase Contrast, use stronger key fills and borders. `.bar` already follows Reduce Transparency. | Low | S |
| A3 | Large text (`large-*`) | The game screens truncate and wrap at the largest size (see "Large text" below). | §7 Dynamic Type: reflow instead of truncation. | See "Large text" below. | High | S |
| A4 | Game screens | VoiceOver labels exist for the keys ("Triple 20"), the rows and the events. The checkout is a separate element from the score. | §7 "Pontus, 87 remaining, checkout T17 D18" as one element. | Put the checkout into the label of the active player (hero area, G1). Announce "Next: Erik" at a turn change. | Low | S |

## Large text

See `docs/ux-screenshots/before/large-*.png` (`AccessibilityXXXL`). The tour could not start the Shanghai game at this size, so `large-15` is missing.

| # | Screen | Result at the largest size | Proposed fix | Impact | Effort |
|---|---|---|---|---|---|
| A3a | X01 game (`large-05`…`large-08`) | The pad stays usable (capped at `xxxLarge`). The scoreboard shows only 1 player. The visit total wraps into two lines ("6" / "0"), the stats line truncates ("Legs 0 · 1 da…"), and the checkout route is cut off at the right. The header title truncates. | Cap the game screen at `.accessibility2` (G13). The hero area (G1) has a fixed layout. | High | S |
| A3b | Cricket game (`large-13`) | Not usable: only 1 player column shows, the target labels become "…", and the visit strip truncates the name to "E…". | Cap at `.accessibility2`. Give the target column a scaled width. | Medium | S |
| A3c | X01 setup (`large-02`, `large-04`) | The options fill several screens. The players are about 10 swipes down. The bottom Start bar covers about a quarter of the screen. | "More Options" (P3) puts the players near the top. | Medium | S |
| A3d | Stats (`large-25`, `large-26`) | The first screen shows only the filters. The numbers start after 1–2 swipes. | Filter summary row (S1). | Medium | M |
| A3e | Play, Players, History, Settings, rules sheet | These reflow correctly (system lists and an HStack for the rows). No change. | – | – | – |

## Tap counts (§10)

| Task | Target | Now | Notes |
|---|---|---|---|
| Record a single | 1 | 1 | |
| Record a double or triple | 2 | 2 | DOUBLE or TRIPLE, then the number. |
| Undo last dart | 1 | 1 | |
| Rematch with same players | ≤ 2 from launch | 2 (same mode as the last game), 3 after a result screen | Play → mode → Start. The setup remembers the players of each mode. After a result: Done → mode → Start. The first player does not rotate (only "Random order"). |
| New game with last-used settings | ≤ 3 + player selection | 2 + player selection | Mode → Start. The setup remembers the configuration of each mode. |
| Resume an unfinished game | 1 from Play | 1 | The Resume card. |
| See a player's all-time 3-dart average | ≤ 3 | 3 from the Stats tab, 4 from Players | Stats → Game → X01 (all), if the player is in the 4 default players. Players → Anna → Game → X01 (all). |
| See most common combinations for score 60 | ≤ 4 | 4 + 1–2 scrolls | Stats → (scroll) Visit Combinations → By Score → tap "60". |

## Proposed order for step 2

One theme for each commit, high impact first:

1. Game screen glanceability: hero area with the large score, checkout and visit strip, fixed-height message area (G1, G5, G9, G13, A4).
2. Game screen state changes: bust banner, undo toast, "Next: Erik", match-win haptic, Reduce Motion (G2, G3, G4, G11, A1).
3. Pad: 56 pt keys, Undo separation, modifier label (G6, G7, G8).
4. Rematch on the Play tab and the result screen (P1).
5. Setup: "More Options", frequent players first, Start label (P3, P4, P5, P6).
6. Stats: filter summary sheet, 4 key cards with change, remembered filter, redacted loading (S1, S2, S3, S5).
7. Wording: glossary, specific confirmations, Title Case, name validation, avatar contrast (T1, T2, H1, L1, L2, L3, G10).
8. Smaller items if time permits: Quick Start (P2), leg drill-down (H2), chart titles (S4), leaderboard leader (S6), result Undo (G14), empty-state action (H3), Increase Contrast (A2).
9. Measure the dart-tap latency on the phone (G12).

## Decisions (owner, 2026-12-02)

1. G8: Undo stays in the bottom-right corner. Add a gap and a label.
2. T1: one word for all modes: "Game" (the word that the tabs, the history and the setup already use). "Matches" in the X01 statistics becomes "Games".
3. P1: the Rematch rotates the first player by one.
4. The screenshots stay local (`.gitignore`). They are not in the repository.
5. Step 2 starts with the proposed order.

## Step 2 and 3: result (2026-12-02)

### Done

| Commit | Findings |
|---|---|
| `fc0453a` Game screen | G1–G9, G11, G13, A1, A3a, A3b, A4 |
| `83d6d0c` Rematch | P1 (Play tab card and result screen) |
| `0e43ba8` Setup | P3, P4, P5, P6 |
| `a89a11f` Stats | S1, S2, S3, S5, A3d |
| `70999a8` Wording | T1, T2, H1, G10, L1, L2, L3 |
| `c822037` Smaller items | H3, S4, S6, A2, §9 empty states |
| `8756314` Core flow UI test | §11 |
| `35ca42e` Review fixes | Rematch with archived players, X01 key numbers, "so far" comparison, board margins, shared stats filter, name check, leg-won VoiceOver, 1-player bust text |

### Not done

- P2 Quick Start: the Rematch card and the remembered setup cover the most frequent case (the same game again). Quick Start would add a third way to start a game on the Play tab.
- H2 leg drill-down in the history: a game with many legs still shows all visits in one list.
- H4 restore of a deleted game.
- G12: the time from a tap to the new frame was not measured on the phone. On the simulator, the replay of a game is 0.007 s, and each dart saves on the main thread.
- G14: "Undo Last Dart" stays on the result screen as before.
- §1 tab bar minimised on scroll: tested and removed. A minimised tab bar hides the other tabs, so a change of tab needs one more tap.
- Reduce Motion has no separate screenshot set, because a still image does not show motion. The code uses fades when Reduce Motion is on.
- The "after" set at the largest text size has 33 of 37 screenshots. At that size, the tour did not close the X01 result screen, so `large-12`, `large-14` and `large-16` show the result screen, and `large-13`, `large-15`, `large-17` and `large-18` are missing. Check the Cricket, Shanghai and Klockan game screens at the largest text size by hand.

### Tap counts after the changes

| Task | Target | Before | After |
|---|---|---|---|
| Record a single | 1 | 1 | 1 |
| Record a double or triple | 2 | 2 | 2 |
| Undo last dart | 1 | 1 | 1 |
| Rematch with same players | ≤ 2 from launch | 2 (3 after a result) | 1 (the Rematch card or the result screen), the next player starts |
| New game with last-used settings | ≤ 3 + player selection | 2 + selection | 2 + selection |
| Resume an unfinished game | 1 from Play | 1 | 1 |
| See a player's all-time 3-dart average | ≤ 3 | 3 (Stats tab) | 1 when the remembered filter is X01 (Stats tab), else 5 the first time (Stats → Filters → Game → X01 (all) → Done) |
| See most common combinations for score 60 | ≤ 4 | 4 + scrolls | 4 + scrolls |

The average needs more taps the first time, because the game type is now in the filter sheet. After that, the app remembers the filter, so the next time it is 1 tap.

### Tests

- `swift test` (DartsCore): 151 tests passed.
- App tests (`DartsTests`): 44 tests passed, among them new tests for the rematch, the previous period and the remembered filter.
- UI tests: 8 flows passed (`testCoreFlow`, `testRematch` and `testDuplicatePlayerName` are new). The tour `testUXAuditTour` passed in light, dark and the largest text size (with the gaps above at the largest size).

### Manual checks for the owner on the phone

1. Play one game with one hand at the board. Check that the pad, Undo and the panel are easy to reach.
2. Read the panel from 2–3 m: the name and the score of the player who throws, and the checkout.
3. Do a bust and an undo. Check that the messages are clear and go away without a tap.
4. Turn on VoiceOver and play one visit: the keys, the panel, the next player and the bust.
5. Turn on Reduce Motion and Increase Contrast and look at the game screen.
