# PHASE 13 — DATA CONTRACTS & PUBLIC API SPECIFICATION (REVISION 3)

**Status:** `IN PROGRESS — MILESTONE 13.1 IMPLEMENTED (MILESTONES 13.2–13.6 DESIGN ONLY)`  
**Project:** BEYOND THE PITCH (`Godot 4.4.1`, `GDScript`)  
**Verified Baseline Commit:** `main` @ `d1c5ba4277fb7958b84159c513c9518fc1dbf032`

---

## 1. Complete `MatchStats` 5-Field Fixture Identity Contract

All 5 official identity fields MUST be present on `MatchStats` (`scripts/match/match_stats.gd`) and serialized in `MatchStats.to_dict()`:

| Field / Method | Type | Semantics & Validation Constraint |
| :--- | :--- | :--- |
| `fixture_id` | `String` | Empty (`""`) for standalone/exhibition matches; non-empty deterministic `FixtureData.fixture_id` for career fixtures. |
| `home_club_id` | `String` | Official home club ID. Mandatory non-empty when `fixture_id` is set. Must equal `fixture.home_club_id`. |
| `away_club_id` | `String` | Official away club ID. Mandatory non-empty when `fixture_id` is set. Must equal `fixture.away_club_id` and `!= home_club_id`. |
| `player_club_id` | `String` | Career Pro's club ID. Mandatory non-empty when `fixture_id` is set. Must equal `home_club_id` OR `away_club_id`. |
| `is_player_home` | `bool` | Default `true`. Must satisfy exact invariant `is_player_home == (player_club_id == home_club_id)`. |
| `home_club_name` / `home_short_name` | `String` | Official home club display name & short code (included in `to_dict()`). |
| `away_club_name` / `away_short_name` | `String` | Official away club display name & short code (included in `to_dict()`). |
| `player_team_score` | `int` | `>= 0`. Goals scored by Career Pro's club (Simulation Team `0`). |
| `opponent_team_score` | `int` | `>= 0`. Goals scored by opponent club (Simulation Team `1`). |
| `get_home_goals() -> int` | Method | `return player_team_score if is_player_home else opponent_team_score` |
| `get_away_goals() -> int` | Method | `return opponent_team_score if is_player_home else player_team_score` |
| `validate_fixture_identity() -> Dictionary` | Method | Validates all 5 rules below; returns `{"ok": bool, "error_code": String, "error": String}`. |
| `get_result_code() -> String` | Method | `"WIN"` / `"DRAW"` / `"LOSS"` from Career Pro's perspective (`player_team_score` vs `opponent_team_score`), invariant to Home/Away. |
| `clean_sheet` | `bool` | `opponent_team_score == 0 and minutes_played >= 45`, invariant to Home/Away. |

### `validate_fixture_identity()` Validation Rules (Enforced Before Any Commit)
1. `ERR_MISSING_IDENTITY_FIELD`: If `not fixture_id.is_empty()`, then `home_club_id`, `away_club_id`, and `player_club_id` MUST all be non-empty.
2. `ERR_IDENTICAL_CLUBS`: `home_club_id != away_club_id`.
3. `ERR_PLAYER_CLUB_NOT_IN_FIXTURE`: `player_club_id == home_club_id or player_club_id == away_club_id`.
4. `ERR_HOME_AWAY_FLAG_MISMATCH`: `is_player_home == (player_club_id == home_club_id)`.
5. `ERR_NEGATIVE_SCORE`: `player_team_score >= 0 and opponent_team_score >= 0`.

---

## 2. `MatchManager` & `CareerManager` Transaction Orchestration Contracts

### `MatchManager` (`scripts/autoload/match_manager.gd`)
```gdscript
func start_match(
	p_home_club: Dictionary,
	p_away_club: Dictionary,
	duration: float = DEFAULT_MATCH_DURATION,
	p_fixture_id: String = "",
	p_player_club_id: String = "",
	p_is_player_home: bool = true
) -> MatchStats
```
- Sets `current_stats.fixture_id`, `home_club_id`, `away_club_id`, `player_club_id`, `is_player_home`, plus `match_id = p_fixture_id` when `not p_fixture_id.is_empty()` (otherwise existing timestamp format for standalone/exhibition calls).
- Emits `score_changed(current_stats.get_home_goals(), current_stats.get_away_goals())`.

### `CareerManager` (`scripts/autoload/career_manager.gd`) — Sole Transaction Orchestrator
- Owns `competition_repo: CompetitionRepository` and `competition_manager: CompetitionManager`.
- Public facade APIs:
  - `get_season_phase() -> String` (`"LEAGUE"` for Weeks 1–14, `"OFFSEASON"` for Weeks 15–20)
  - `get_next_player_fixture() -> FixtureData` (`null` during Weeks 15–20 offseason)
  - `validate_matchday_squad(formation_id: String = "4-3-3") -> Dictionary`
  - `build_match_roster_for_club(team_id: int, club: Dictionary, formation_id: String, attack_dir: int, include_career_pro: bool, mode: SquadMatchBridge.MatchMode) -> Dictionary`
  - `apply_match_result(stats: MatchStats) -> Dictionary` — executes the 8-step snapshot-backed atomic transaction (`PRE_VALIDATE` → `STAGE_SNAPSHOT` → `SIMULATE_AI_MATCHWEEK` → `APPLY_CAREER_SYNC` → `APPLY_COMPETITION_BATCH` → `REFRESH_CLUB_MANAGEMENT` → `PERSIST_ATOMIC_SAVE` → `COMMITTED` / `ROLLBACK_SNAPSHOT`).
  - `advance_offseason_week() -> Dictionary` — advances Weeks 15–20 during offseason, refreshes contract statuses, triggers Week 20 → Season `N+1` Week 1 rollover, and persists atomically.
  - `get_league_standings() -> LeagueTableData`
  - `get_season_fixtures(matchweek: int = -1) -> Array[FixtureData]`

---

## 3. `SquadMatchBridge` & Minimum Squad Contracts *(Implemented — Milestone 13.1)*

### `SquadMatchBridge` (`scripts/career/squad_match_bridge.gd`)
```gdscript
class_name SquadMatchBridge
extends RefCounted

enum MatchMode {
	CAREER_FIXTURE, # Managed squad strictly authoritative; NEVER silently falls back
	EXHIBITION      # Generic TeamRoster.build_for_club() fallback permitted
}

const MAX_BENCH_SIZE: int = 7

const ERR_REPO_UNINITIALIZED: String = "ERR_REPO_UNINITIALIZED"
const ERR_CLUB_NOT_FOUND: String = "ERR_CLUB_NOT_FOUND"
const ERR_INVALID_FORMATION: String = "ERR_INVALID_FORMATION"
const ERR_INSUFFICIENT_PLAYERS: String = "ERR_INSUFFICIENT_PLAYERS"
const ERR_NO_GOALKEEPER: String = "ERR_NO_GOALKEEPER"
const ERR_DUPLICATE_PLAYER_ID: String = "ERR_DUPLICATE_PLAYER_ID"
const ERR_WRONG_CLUB_OWNERSHIP: String = "ERR_WRONG_CLUB_OWNERSHIP"
const ERR_CAREER_PRO_INVALID: String = "ERR_CAREER_PRO_INVALID"
const ERR_ROSTER_VALIDATION_FAILED: String = "ERR_ROSTER_VALIDATION_FAILED"

static func validate_managed_lineup(
	repo: TransferMarketRepository,
	club_id: String,
	formation_id: String,
	require_career_pro: bool = false,
	career_pro: PlayerData = null
) -> Dictionary

static func build_team_roster(
	p_team_id: int,
	club: Dictionary,
	p_formation_id: String,
	p_attack_direction: int,
	repo: TransferMarketRepository,
	career_pro: PlayerData = null,
	max_subs: int = TeamRoster.DEFAULT_BENCH_SIZE,
	mode: int = MatchMode.CAREER_FIXTURE,
	explicit_starter_ids: Array[String] = [],
	explicit_sub_ids: Array[String] = []
) -> Dictionary
```

### Selling Club Minimum Squad Validation Contract (`SquadManagementSystem` & `TransferNegotiationSystem`)
- Constants (`SquadManagementSystem`):
  - `MIN_LEGAL_SQUAD_SIZE: int = 11` (hard legal matchday floor)
  - `MIN_OPERATIONAL_SQUAD_SIZE: int = 12` (operational post-settlement transfer floor preserving `1` substitute)
  - `MIN_GOALKEEPERS: int = 1`
- Reusable Validators (`SquadManagementSystem`):
  - `evaluate_squad_integrity(repo: TransferMarketRepository, club_id: String, exclude_player_id: String = "") -> Dictionary`
  - `validate_selling_club_after_departure(repo: TransferMarketRepository, club_id: String, departing_player_id: String) -> Dictionary`
- Error codes:
  - `ERR_SELLING_CLUB_MIN_SQUAD`: Selling/releasing club would drop below `12` registered available players after departure.
  - `ERR_SELLING_CLUB_MIN_GK`: Selling/releasing club would drop below `1` registered available goalkeeper after departure.
- Enforcement: checked pre-mutation (zero partial writes, zero `processed_tx_ids` recorded on rejection) in `TransferNegotiationSystem.submit_offer()`, `TransferNegotiationSystem.complete_transfer()`, and `SquadManagementSystem.remove_transferred_player()`.

---

## 4. Competition Models & Pure Services (`scripts/career/competition/`)

| Class | Key Fields / Public API | Mutation Authority |
| :--- | :--- | :--- |
| `CompetitionData` | `competition_id` (`"nusantara_championship"`), `name`, `short_name`, `club_ids` (8 clubs), `rounds = 2` (`56` fixtures / `14` MW / `4`/MW / `14`/club), `points_win/draw/loss` (`3/1/0`), `tie_breakers`, `promotion_relegation_enabled = false`, `promotion_slots = 0`, `relegation_slots = 0`, `validate()`, `to_dict()`, `from_dict()`. | Data model |
| `SeasonData` | `season_key`, `competition_id`, `season_number`, `status` (`NOT_STARTED`/`IN_PROGRESS`/`COMPLETED`), `current_matchweek` (`1..14`), `total_matchweeks` (`14`), `fixture_ids` (`56`), `champion_club_id`, `completed_summary`. | Data model |
| `MatchResultData` | `fixture_id`, `home_club_id`, `away_club_id`, `home_goals` (`>= 0`), `away_goals` (`>= 0`), `played_by_user`, `match_id`, `recorded_season`, `recorded_week`, `validate()`. | Immutable result |
| `FixtureData` | `fixture_id`, `competition_id`, `season_number`, `matchweek`, `round_number` (`1`/`2`), `home_club_id`, `away_club_id`, `status` (`SCHEDULED`/`IN_PROGRESS`/`COMPLETED`/`POSTPONED`), `result: MatchResultData`. | Data model |
| `LeagueTableData` | Derived `rows` (`position`, `club_id`, `club_name`, `short_name`, `club_tier`, `played`, `won`, `drawn`, `lost`, `gf`, `ga`, `gd`, `points`, `form`). | Derived view only |
| `CompetitionRepository` | `competitions_by_id`, `seasons_by_key`, `fixtures_by_id`, `season_history`, `processed_fixture_ids`, `active_season_key`, `version_counter`, `to_dict()`, `from_dict()`. | Authoritative store |
| `FixtureGenerator` | `generate_round_robin(competition, season_number)`, `validate_schedule(competition, fixtures)`. Supports even (`n = 8` → `56` fixtures) and odd (`BYE`) counts deterministically. | Pure stateless |
| `StandingsSystem` | `compute_table(repo, season_key, clubs_lookup)` (O(1) `version_counter` cache), `recalculate_from_fixtures(comp, fixtures, clubs_lookup)`. | Read-only / cached |
| `SeasonCalendar` | `start_new_season(...)`, `get_next_fixture_for_club(...)`, `get_matchweek_fixtures(...)`, `get_upcoming_fixtures(...)`, `get_completed_fixtures(...)`, `is_offseason(week: int) -> bool` (`week >= 15 and week <= 20`). | Pure queries & init |
| **`AICompetitionSimulator`** | `simulate_fixture(...) -> MatchResultData`, `simulate_matchweek_ai_fixtures(...) -> Array[MatchResultData]`. Seeded by FNV-1a(`fixture_id`). | **Strictly read-only (ZERO mutations)** |
| **`CompetitionResultSync`** | `validate_result(repo, result)`, `build_user_result_from_stats(repo, stats, season, week)`, `apply_matchweek_batch(repo, results, clubs_lookup)`, `reconcile_matchweek_state(repo, season_key, clubs_lookup)`. | **Sole writer to `CompetitionRepository` (NEVER calls `SaveManager` or `CareerMatchSync`)** |
| `CompetitionManager` | Pure `RefCounted` facade owned by `CareerManager` (autoload count stays fixed at **5**). | Delegates cleanly |
