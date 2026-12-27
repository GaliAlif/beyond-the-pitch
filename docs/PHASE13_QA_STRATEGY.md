# PHASE 13 — QA & REGRESSION STRATEGY (REVISION 3)

**Status:** `IN PROGRESS — MILESTONE 13.1 VERIFIED (28 / 28 SUITES, 1,023 / 1,023 ASSERTIONS; MILESTONES 13.2–13.6 PENDING)`  
**Project:** BEYOND THE PITCH (`Godot 4.4.1`, `GDScript`)  
**Protected Baseline (`main @ d1c5ba4`):** `26 / 26` suites (`966 / 966` assertions, `0` errors, `0` warnings, `0` leaks, `SaveManager.SAVE_VERSION = 1`)

---

## 1. Non-Negotiable Quality Invariants

1. **Zero Deletion or Weakening of Existing Tests**: All 26 Phase 0–12 suites (`966` assertions) remain intact and passing.
2. **`SaveManager.SAVE_VERSION = 1` Preserved**: Legacy pre-Phase-10, Phase 10–11, and Phase 12 saves load with zero data loss.
3. **Strict Career Squad Authority**: `MatchMode.CAREER_FIXTURE` halts invalid squads with explicit `ERR_*` codes — never silently falls back.
4. **Complete 5-Field Home/Away Identity**: `fixture_id`, `home_club_id`, `away_club_id`, `player_club_id`, and `is_player_home` validated before commit; Career Pro stats invariant to Home vs. Away venue.
5. **Transaction Ownership Separation**: `CareerManager` orchestrates snapshots, sync, and atomic save/rollback; `AICompetitionSimulator` is strictly read-only; `CompetitionResultSync` writes only to `CompetitionRepository`.
6. **20-Week Season Calendar Alignment**: Weeks `1–14` league, Weeks `15–20` offseason, Week `20` → Season `N+1` Week `1`, matching `WEEKS_PER_SEASON = 20`.
7. **Minimum Squad Protection**: Transfers/removals reject reducing any club below `12` registered available players (hard floor `11`) or below `1` available GK.

---

## 2. Mandatory Explicit QA Test Cases (Revision 3)

Every case below is a required automated assertion before Phase 13 sign-off:

| # | Mandatory QA Scenario | Target Suite(s) | Exact Verification Criteria |
|---:| :--- | :--- | :--- |
| 1 | **Home AND Away Player Fixtures** | `test_phase13_result_sync_save.gd`, `test_phase13_competition_qa.tscn` | Play/sync a Home fixture (`is_player_home = true`, e.g., `2–0` win) AND an Away fixture (`is_player_home = false`, `player_team_score = 2, opponent_team_score = 0`): verify `get_home_goals()` / `get_away_goals()` map `(2,0)` for Home and `(0,2)` for Away, Career Pro gets `wins += 1`, `clean_sheet = true`, accurate goals/rating in BOTH, and Career Pro's club receives `+3 pts` in standings in BOTH. |
| 2 | **Missing or Mismatched `away_club_id`** | `test_phase13_result_sync_save.gd` | Submit `MatchStats` with empty `away_club_id`, `away_club_id == home_club_id`, `away_club_id != fixture.away_club_id`, `player_club_id` not in fixture, or inverted `is_player_home`: assert `validate_fixture_identity()` / `PRE_VALIDATE` rejects with exact `ERR_*` code and `0` mutations to `PlayerData` or `CompetitionRepository`. |
| 3 | **Duplicate Fixture Submission** | `test_phase13_result_sync_save.gd`, `test_phase13_competition_qa.tscn` | Submit same completed `fixture_id` twice in-session AND replay after disk save/reload: assert `{"ok": false, "already_applied": true}`, zero duplicate XP/goals/matches on `PlayerData`, zero duplicate points/played in `StandingsSystem`. |
| 4 | **Save Failure & In-Memory Rollback** | `test_phase13_result_sync_save.gd` | Simulate `SaveManager.save_career()` failure (unwritable path / error return) during `CareerManager` commit: assert `ROLLBACK_SNAPSHOT` restores `PlayerData` (XP, goals, matches, week, `applied_match_ids`), `TransferMarketRepository`, and `CompetitionRepository` (`fixture.status == SCHEDULED`, `processed_fixture_ids` clean), and resets `stats.rewards_applied = false`. |
| 5 | **Reload & Transaction Reconciliation** | `test_phase13_result_sync_save.gd`, `test_phase13_competition_qa.tscn` | Save mid-season, reload from disk, call `CompetitionResultSync.reconcile_matchweek_state()` repeatedly: assert idempotency (never double-advances matchweek), exact recalculated standings parity, and `.bak` backup recovery when primary JSON is corrupted. |
| 6 | **Week 14 → Offseason Transition** | `test_phase13_fixtures_calendar.gd`, `test_phase13_result_sync_save.gd`, `test_phase13_competition_qa.tscn` | Complete `MW 14` (56th fixture): assert `SeasonData.status == COMPLETED`, `champion_club_id` matches rank-1 club, summary archived in `season_history`, `player.week == 15`, `get_season_phase() == "OFFSEASON"`, `get_next_player_fixture() == null`, and training/transfers/renewals remain functional during Weeks 15–20. |
| 7 | **Week 20 → Next Season Transition** | `test_phase13_result_sync_save.gd`, `test_phase13_competition_qa.tscn` | Advance offseason Weeks `15 → 20` and complete Week `20`: assert `player.season += 1`, `player.age += 1`, `player.week == 1`, new `club_objective` generated, new `Season N+1` created (`56` fresh fixtures, `MW 1/14`), Phase 12 squads/contracts/club tiers preserved, and contract expiration alerts updated accurately. |
| 8 | **AI Club Minimum Squad Enforcement** | `test_phase13_squad_bridge.gd` | Attempt to buy/remove players from an AI club down to 12 players (succeeds), then attempt to buy a 13th/last-GK player that would drop the selling club to `11` players or `0` GKs: assert rejection with `ERR_SELLING_CLUB_MIN_SQUAD` / `ERR_SELLING_CLUB_MIN_GK`. Also verify `SquadMatchBridge` in `CAREER_FIXTURE` mode blocks kickoff if a club has `< 11` available players or `0` available GKs (`used_fallback == false`). |
| 9 | **Legacy Phase 1–12 Live QA Compatibility** | All 13 existing live OpenGL suites + 13 existing headless unit suites | Verify all 26 existing Phase 0–12 suites pass `966 / 966` (`0` regressions, `0` weakened assertions), including direct `football_match.tscn` test launches, `runtime_e2e_qa.tscn`, `test_phase10_career_qa.tscn`, `test_phase11_perf_regression.tscn`, and `test_phase12_management_qa.tscn`. |

---

## 3. Per-Milestone QA Gates

| Milestone | New Automated Suite(s) | Mandatory Regression Gate |
| :---: | :--- | :--- |
| **13.1** *(Verified)* | `tests/unit/test_phase13_squad_bridge.gd` (`38/38`) + `tests/runtime/test_phase13_squad_bridge_qa.tscn` (`19/19`) | **PASSED**: Full `28/28` sweep (`1,023/1,023` assertions; `14/14` headless `657/657` + `14/14` live OpenGL `366/366`) + `test_phase11_perf_regression` (`462.2 FPS`, `0.00MB`, `0` orphans) + static validator (`116` scripts, `0` err/warn) + `--verbose --quit-after 15` Default & Dummy Audio (`0` leaks) |
| **13.2** | `tests/unit/test_phase13_competition_core.gd` | `--headless --import` + static validator + all 13 prior unit suites |
| **13.3** | `tests/unit/test_phase13_fixtures_calendar.gd` | Static validator + all prior unit suites |
| **13.4** | `tests/unit/test_phase13_standings.gd` | Static validator + all prior unit suites |
| **13.5** | `tests/unit/test_phase13_result_sync_save.gd` | **ALL 26 prior suites (`966/966`)** + static validator |
| **13.6** | `tests/runtime/test_phase13_competition_qa.tscn` (4+ visual QA screenshots) | **Full unbroken Phases 1–13 sweep** + `test_phase11_perf_regression` + static validator + `--verbose --quit-after 15` (Default & Dummy Audio) |
