# PHASE 13 — IMPLEMENTATION ROADMAP (REVISION 3 — MILESTONES 13.0–13.6)

**Status:** `IN PROGRESS — MILESTONE 13.1 COMPLETE (PENDING APPROVAL); MILESTONES 13.2–13.6 NOT STARTED`  
**Project:** BEYOND THE PITCH (`Godot 4.4.1`, `GDScript`)  
**Verified Git Baseline:** `main` @ `d1c5ba4277fb7958b84159c513c9518fc1dbf032` (`checkpoint: Phases 0-12 officially approved`)

---

## Milestone Dependency Graph

```mermaid
flowchart LR
    M0["13.0 Architecture & Revision 3 Gate"] --> M1["13.1 SquadMatchBridge & Min Squad Floor"]
    M0 --> M2["13.2 Competition Domain Core"]
    M2 --> M3["13.3 FixtureGenerator & 20-Week SeasonCalendar"]
    M3 --> M4["13.4 StandingsSystem"]
    M1 --> M5["13.5 AICompetitionSimulator, CompetitionResultSync & CareerManager Atomic Commit"]
    M4 --> M5
    M5 --> M6["13.6 Offseason, Season Rollover & Career UI"]
```

---

## Milestone 13.0 — Architecture Audit & Revision 3 Gate (Complete)

1. **Objective**: Lock all Phase 13 architecture contracts (8-club double round-robin, strict `SquadMatchBridge`, 5-field `MatchStats` identity, `AICompetitionSimulator` separation, `CareerManager` transaction ownership, 20-week league+offseason calendar, selling-club minimum squad floor).
2. **Files Created**: Design docs only (`docs/PHASE13_{ARCHITECTURE_BLUEPRINT,DATA_CONTRACTS,IMPLEMENTATION_ROADMAP,QA_STRATEGY,SAVE_COMPATIBILITY_DESIGN}.md`).
3. **Existing Files Modified**: `docs/REALISM_OVERHAUL_ROADMAP.md` (status only).
4. **Acceptance Criteria**: All 5 design docs consistent, `NON_DOC_CHANGES = 0`, baseline commit `d1c5ba4` untouched, static validator `0` errors / `0` warnings.
5. **Dependencies**: Approved Phase 12 checkpoint (`d1c5ba4`).

---

## Milestone 13.1 — `SquadMatchBridge` & Minimum Squad Protection *(IMPLEMENTED & VERIFIED — PENDING APPROVAL)*

1. **Objective**: Connect Phase 12 managed squads into `TeamRoster` & `FootballMatch` with strict `CAREER_FIXTURE` vs `EXHIBITION` policy AND enforce selling-club minimum squad protection (`12` operational / `11` legal floor + `>= 1` GK) so AI and player clubs cannot be stripped below a valid matchday XI.
2. **Files Created**:
   - `scripts/career/squad_match_bridge.gd` (`SquadMatchBridge`)
   - `tests/unit/test_phase13_squad_bridge.gd` (`38/38` assertions)
   - `tests/runtime/test_phase13_squad_bridge_qa.tscn` & `tests/runtime/test_phase13_squad_bridge_qa.gd` (`19/19` assertions)
3. **Existing Files Modified**:
   - `scripts/career/squad/squad_management_system.gd` (`MIN_LEGAL_SQUAD_SIZE = 11`, `MIN_OPERATIONAL_SQUAD_SIZE = 12`, `MIN_GOALKEEPERS = 1`, `evaluate_squad_integrity()`, `validate_selling_club_after_departure()`, and pre-mutation guard in `remove_transferred_player()`).
   - `scripts/career/negotiation/transfer_negotiation_system.gd` (pre-mutation selling-club minimum squad check in `submit_offer()` & `complete_transfer()`).
   - `scripts/autoload/career_manager.gd` (`validate_career_match_squads()`, `can_play_match()`, `prepare_career_match()`, `consume_pending_match_mode()`, `build_match_roster_for_club()`).
   - `scripts/career/career_dashboard.gd` (`_on_kickoff_pressed()` validates & prepares `CAREER_FIXTURE` mode and surfaces explicit errors on failure).
   - `scripts/match/football_match.gd` (validates & builds both rosters BEFORE `MatchManager.start_match()`, halts cleanly with zero partial state on invalid `CAREER_FIXTURE`, and preserves standalone `EXHIBITION` for direct Phase 1–11 QA scenes).
4. **Public APIs / Data Structures**: `SquadMatchBridge.MatchMode`, `ERR_*` codes (including `ERR_WRONG_CLUB_OWNERSHIP`), `validate_managed_lineup()`, `build_team_roster()`, `SquadManagementSystem.evaluate_squad_integrity()`, `validate_selling_club_after_departure()`, `ERR_SELLING_CLUB_MIN_SQUAD`, `ERR_SELLING_CLUB_MIN_GK`.
5. **Verified Test Results**:
   - **New Phase 13.1 Suites**: `2 / 2` suites — **`57 / 57` assertions passed** (`38/38` headless unit + `19/19` live OpenGL).
   - **Full Regression Gate**: **`28 / 28` suites — `1,023 / 1,023` assertions passed** (`26/26` baseline suites `966/966`, `0` regressions, `0` weakened tests).
   - **Static Validator**: `116 GDScripts, 5 autoloads, 24 PNGs, 8 WAVs — 0 errors, 0 warnings`.
   - **Performance (`test_phase11_perf_regression.tscn`, AC power)**: `462.2 FPS`, `objs=337.7`, `mem_delta=0.00MB`, `orphans=0` (`22/22` passed).
   - **Verbose Shutdown Leak Checks**: Default & Dummy audio `EXIT=0`, `0` orphans, `0` leaked RIDs.
6. **Dependencies**: Milestone 13.0 approved. *(Milestone 13.2 NOT started — awaiting explicit user approval.)*

---

## Milestone 13.2 — Competition Domain Core

1. **Objective**: Implement pure autoload-free competition models and `CompetitionRepository` with `promotion_relegation_enabled = false`, independent club tier preservation, and strict validation.
2. **Files Likely Created**:
   - `scripts/career/competition/{competition_data,season_data,match_result_data,fixture_data,league_table_data,competition_repository}.gd`
   - `tests/unit/test_phase13_competition_core.gd`
3. **Existing Files Modified**: None.
4. **Regression Gate**: `--headless --import` + static validator + all 13 prior headless unit suites.
5. **Dependencies**: Milestone 13.0 approved.

---

## Milestone 13.3 — `FixtureGenerator` & 20-Week `SeasonCalendar`

1. **Objective**: Implement deterministic Circle-Method `FixtureGenerator` (`8` clubs → `56` fixtures, `14` matchweeks, `4`/week, `14`/club, plus odd-team `BYE` support) and `SeasonCalendar` encoding the 20-week season structure (`Weeks 1–14` league, `Weeks 15–20` offseason, `Week 20` → Season `N+1` Week `1`).
2. **Files Likely Created**:
   - `scripts/career/competition/fixture_generator.gd`
   - `scripts/career/competition/season_calendar.gd`
   - `tests/unit/test_phase13_fixtures_calendar.gd`
3. **Existing Files Modified**: None.
4. **Regression Gate**: Static validator + all prior unit suites.
5. **Dependencies**: Milestone 13.2 complete.

---

## Milestone 13.4 — `StandingsSystem`

1. **Objective**: Implement deterministic standings computation (`Points = 3*W + D`, configurable tie-breakers, O(1) `version_counter` cache) strictly derived from completed `FixtureData`.
2. **Files Likely Created**:
   - `scripts/career/competition/standings_system.gd`
   - `tests/unit/test_phase13_standings.gd`
3. **Existing Files Modified**: None.
4. **Regression Gate**: Static validator + all prior unit suites.
5. **Dependencies**: Milestone 13.3 complete.

---

## Milestone 13.5 — `AICompetitionSimulator`, `CompetitionResultSync`, 5-Field Home/Away & `CareerManager` Atomic Commit

1. **Objective**: Implement read-only `AICompetitionSimulator`, sole competition writer `CompetitionResultSync`, complete 5-field `MatchStats` identity (`fixture_id`, `home_club_id`, `away_club_id`, `player_club_id`, `is_player_home`), `CareerManager` snapshot-backed transaction orchestration, and `SAVE_VERSION = 1` optional `"competitions"` persistence.
2. **Files Likely Created**:
   - `scripts/career/competition/ai_competition_simulator.gd`
   - `scripts/career/competition/competition_result_sync.gd`
   - `scripts/career/competition/competition_manager.gd`
   - `tests/unit/test_phase13_result_sync_save.gd`
3. **Existing Files Likely Modified**:
   - `scripts/match/match_stats.gd` (complete 5-field identity contract + `validate_fixture_identity()` + `get_home_goals()` / `get_away_goals()` + `to_dict()`).
   - `scripts/autoload/match_manager.gd` (optional `p_fixture_id`, `p_player_club_id`, `p_is_player_home` on `start_match()`; official `(home_goals, away_goals)` on `score_changed`).
   - `scripts/match/football_match.gd` (official venue scoreboard + fixture metadata into `MatchManager`).
   - `scripts/match/match_summary.gd` (official venue scoreline + `[HOME]`/`[AWAY]` tag + Career Pro results).
   - `scripts/autoload/save_manager.gd` (optional 4th param `competitions: Dictionary = {}`; `SAVE_VERSION = 1` unchanged).
   - `scripts/autoload/career_manager.gd` (sole transaction orchestrator: 8-step snapshot-backed `apply_match_result()` + `advance_offseason_week()` + legacy v1 loading).
4. **Regression Gate**: **ALL 26 prior suites (`966/966`)** + `test_phase13_result_sync_save.gd` + static validator.
5. **Dependencies**: Milestones 13.1 and 13.4 complete.

---

## Milestone 13.6 — Offseason Progression & `CareerDashboard` Competition UI

1. **Objective**: Build on-demand `CompetitionsView` (Standings, Matchweek Fixtures, Results, Season History) and update `MatchdayView` for League vs. Offseason (`Weeks 15–20` with `Advance Offseason Week` & optional `Exhibition`), verifying clean 720p layout and full Phases 1–13 QA.
2. **Files Likely Created**:
   - `scripts/career/ui/competitions_view.gd`
   - `tests/runtime/test_phase13_competition_qa.tscn` & `tests/runtime/test_phase13_competition_qa.gd`
   - `docs/PHASE13_QA_REPORT.md` & `docs/PHASE13_COMPETITION_SYSTEM.md`
3. **Existing Files Likely Modified**:
   - `scenes/career/career_dashboard.tscn` & `scripts/career/career_dashboard.gd` (preserving 100% of existing node paths; zero per-frame polling).
4. **Regression Gate**: Complete unbroken Phases 1–13 sweep (all unit + all live OpenGL + `test_phase11_perf_regression` + static validator + `--verbose --quit-after 15` Default & Dummy Audio + visual screenshot inspection).
5. **Dependencies**: Milestone 13.5 complete.
