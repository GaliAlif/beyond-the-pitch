# PHASE 13 — ARCHITECTURE BLUEPRINT (REVISION 3)
## CAREER WORLD & COMPETITION ENGINE

**Status:** `IN PROGRESS — MILESTONE 13.1 COMPLETE (AWAITING USER APPROVAL FOR MILESTONE 13.2)`  
**Project:** BEYOND THE PITCH (`Godot 4.4.1`, `GDScript`, Windows & Android)  
**Verified Git Baseline:** `main` @ `d1c5ba4277fb7958b84159c513c9518fc1dbf032` (`Phases 0–12 Officially Approved`, `26/26` suites, `966/966` assertions, `SaveManager.SAVE_VERSION = 1`)  
**Milestone 13.1 Verification:** `28/28` suites (`1,023/1,023` assertions), `0` errors, `0` warnings, `0` leaks (`SaveManager.SAVE_VERSION = 1` preserved)

---

## 1. Architectural Decisions Locked (Revisions 1–3)

1. **Unified 8-Club Double Round-Robin Competition**: `competition_id = "nusantara_championship"` (`56` fixtures, `14` matchweeks, `4` matches/week, `14` matches/club = `7` H / `7` A, `0` byes). Club `tier` metadata (`5` Tier-1, `2` Tier-2, `1` Tier-3) is preserved independently; promotion/relegation remains strictly disabled (`promotion_relegation_enabled = false`) until tier rosters expand.
2. **Strict `SquadMatchBridge` Policy**: `MatchMode.CAREER_FIXTURE` treats managed squads as strictly authoritative and halts match initialization on any invalid squad with explicit `ERR_*` errors (**never silently falls back**). `MatchMode.EXHIBITION` allows `TeamRoster.build_for_club()` fallback strictly for non-career/exhibition matches.
3. **Complete 5-Field Home/Away Identity Contract**: `fixture_id`, `home_club_id`, `away_club_id`, `player_club_id`, and `is_player_home` with strict validation rules enforced across `MatchManager`, `FootballMatch`, `MatchStats`, `MatchSummary`, `CareerMatchSync`, and `CompetitionResultSync`.
4. **`AICompetitionSimulator` Separation**: Pure read-only deterministic AI match simulator decoupled from `CompetitionResultSync` (sole authoritative writer for competition results and `processed_fixture_ids`).
5. **`CareerManager` Transaction Orchestration Ownership**: `CareerManager` owns the complete career match transaction (`PRE_VALIDATE` → `STAGE_SNAPSHOT` → `SIMULATE_AI_MATCHWEEK` → `APPLY_CAREER_SYNC` → `APPLY_COMPETITION_BATCH` → `REFRESH_CLUB_MANAGEMENT` → `PERSIST_ATOMIC_SAVE` → `COMMITTED` / `ROLLBACK_SNAPSHOT`). `CompetitionResultSync` writes only to `CompetitionRepository` and never commits the full career transaction.
6. **Resolved 20-Week Season Calendar**: Weeks `1–14` = 14 league matchweeks; Weeks `15–20` = 6-week Offseason (training, recovery, transfers, contract renewals, optional exhibitions); Week `20` completion triggers Season `N → N+1` rollover at `Week 1`, preserving `WEEKS_PER_SEASON = 20` and Phase 10 standalone test compatibility.
7. **Selling Club Minimum Squad Protection**: Transfer validation enforces an operational minimum of **`12` registered available players** (preserving `1` substitute above the **`11`-player hard legal floor**) and **`>= 1` registered available goalkeeper**; zero silent exceptions allow an invalid squad into a career fixture.

---

## 2. Competition Structure & 20-Week Season Calendar

### A. Unified 8-Club Double Round-Robin
Using all 8 clubs from `data/clubs.json` (preserving each club's independent `tier` `1`/`2`/`3` metadata in `clubs.json` and `TransferMarketRepository.clubs_by_id`):
- **Total fixtures**: `8 × 7 = 56`
- **Matchweeks**: `14` (`MW 1–7` Round 1, `MW 8–14` Round 2 with Home/Away reversed)
- **Matches per matchweek**: `4` (`0` byes)
- **Matches per club**: `14` (`7` Home, `7` Away)
- **Promotion/Relegation**: `promotion_relegation_enabled = false`, `promotion_slots = 0`, `relegation_slots = 0`.
- **Deferred Scope**: Knockout cups, extra time, and penalty shootouts remain deferred out of Phase 13.

### B. 20-Week Season Calendar (`WEEKS_PER_SEASON = 20`)

```mermaid
flowchart LR
    W1["Weeks 1-14: League Season (MW 1..14, 56 Fixtures)"] -->|"MW 14 Complete -> SeasonData.COMPLETED"| W15["Weeks 15-20: Offseason (6 Weeks)"]
    W15 -->|"Training, Recovery, Transfers, Renewals, Exhibitions"| W20["Week 20 Complete"]
    W20 -->|"Season Rollover: season+1, age+1, week=1, new 56 Fixtures"| NEXT["Season N+1, Week 1 (MW 1)"]
```

| Period | `player.week` | `SeasonData.status` | Permitted Activities & Rules |
| :--- | :---: | :---: | :--- |
| **Competition Season** | `1 .. 14` | `IN_PROGRESS` | 1 scheduled league fixture per club per week (`MW 1..14`). Completing the match advances `player.week += 1` and `current_matchweek += 1`. Training, recovery, transfers, and renewals available between fixtures. |
| **Week 14 Transition** | `14 → 15` | `IN_PROGRESS → COMPLETED` | Upon completing `MW 14` (all `56` fixtures `COMPLETED`), champion is crowned, immutable summary is archived to `repo.season_history`, and Career News announces final league finish. |
| **Offseason Period** | `15 .. 20` | `COMPLETED` (`OFFSEASON`) | `get_next_player_fixture()` returns `null`. Player may train, recover, negotiate transfers, renew expiring contracts, manage squad roles, play optional `EXHIBITION` friendlies (no league standings impact), or click **Advance Offseason Week** (`CareerManager.advance_offseason_week()`), which increments `player.week += 1`, refreshes contract expiration statuses, and auto-saves. |
| **Week 20 Rollover** | `20 → 1` (`season + 1`) | New `SeasonData` (`IN_PROGRESS`, `MW 1`) | Completing Week 20 increments `player.season += 1`, `player.age += 1`, resets `player.week = 1`, generates a new season `club_objective`, refreshes contracts (contracts expiring at `S(N+1) W1` transition cleanly), and generates Season `N+1`'s `56`-fixture schedule via `SeasonCalendar.start_new_season()`. |

**Phase 10 & Legacy Compatibility**:
- `WEEKS_PER_SEASON = 20` remains identical across `CareerManager`, `CareerMatchSync`, `ContractData`, and `SeasonCalendar` (zero drift in contract remaining-week calculations!).
- Standalone Phase 10 unit tests invoking `CareerMatchSync.sync_match_to_career()` directly without a `CompetitionRepository` continue rolling over at `week > 20` identically.
- Legacy v1 saves loaded at `Week 1..14` start the unified league for `player.season`; legacy saves loaded at `Week 15..20` enter `OFFSEASON` cleanly until Week 20 triggers Season `player.season + 1`.

---

## 3. `SquadMatchBridge` & Minimum Squad Protection Policy *(Implemented — Milestone 13.1)*

### A. Career vs. Exhibition Failure Policy
- **`MatchMode.CAREER_FIXTURE`**: Implemented in `scripts/career/squad_match_bridge.gd` (`SquadMatchBridge`) and wired through `CareerManager.prepare_career_match()` / `CareerDashboard._on_kickoff_pressed()` / `FootballMatch._build_validated_rosters()`. Managed squad in `TransferMarketRepository` + `SquadManagementSystem` is strictly authoritative. Any invalid squad (`< 11` available registered players, `0` available GKs, uninitialized repo, unknown club, duplicate ID, foreign club player `ERR_WRONG_CLUB_OWNERSHIP`, invalid Career Pro, or `TeamRoster.validate().ok == false`) **stops match initialization cleanly before `MatchManager.start_match()`** with explicit `ERR_*` codes and user-facing errors. **Never silently falls back to `TeamRoster.build_for_club()`.**
- **`MatchMode.EXHIBITION`**: Standalone preview, non-career exhibition, and direct Phase 1–11 QA scene launches without an active scheduled fixture fall back cleanly to `TeamRoster.build_for_club()` (`used_fallback = true`).

### B. Protecting AI & Player Club Squad Validity (Minimum Squad Floor)
To prevent multi-season transfers from ever stripping an AI selling club (or player club) below a legal matchday squad:
- **Hard Legal Floor**: **`11` registered available players** AND **`>= 1` registered available goalkeeper** (`MIN_LEGAL_SQUAD_SIZE = 11`, `MIN_GOALKEEPERS = 1`).
- **Operational Minimum (Transfer Enforcement Policy)**: **`12` registered available players** (`MIN_OPERATIONAL_SQUAD_SIZE = 12`, preserving `1` substitute slot above the Starting XI) AND **`>= 1` registered available goalkeeper**.
- **Enforcement Points**:
  - `TransferNegotiationSystem.submit_offer()` and `complete_transfer()` check the selling club's post-transfer available count (`after_count >= 12` and `after_gk_count >= 1`). If violated, the transfer is rejected cleanly with `ERR_SELLING_CLUB_MIN_SQUAD` or `ERR_SELLING_CLUB_MIN_GK`.
  - `SquadManagementSystem.remove_transferred_player()` enforces the same guard when releasing/removing a player without replacement.
- **Emergency Exception Policy**:
  - **Zero silent exceptions for entering a career fixture**: If a club ever falls below `11` available players or `0` available GKs (e.g., via future injury/suspension or tampered save), `SquadMatchBridge` in `CAREER_FIXTURE` mode MUST still halt match initialization with explicit `ERR_*` errors.
  - The `12`-player operational transfer floor acts as a preventive buffer; `11` available players + `1` available GK remains the legal matchday floor if a future feature causes 1 temporary absence.

---

## 4. Complete 5-Field Home/Away Identity Contract

### Official Identity Fields (`MatchStats`)
Every career fixture carries all 5 mandatory identity fields across the pipeline:
1. `fixture_id: String`
2. `home_club_id: String`
3. `away_club_id: String`
4. `player_club_id: String`
5. `is_player_home: bool`

### Mandatory Identity Validation Rules
1. When `fixture_id` is non-empty, `home_club_id`, `away_club_id`, and `player_club_id` MUST all be non-empty.
2. `home_club_id != away_club_id` (distinct clubs).
3. `player_club_id == home_club_id or player_club_id == away_club_id`.
4. `is_player_home == (player_club_id == home_club_id)` (exact boolean agreement).
5. `player_team_score >= 0 and opponent_team_score >= 0`, mapping to official venue goals:
   - `get_home_goals() = player_team_score if is_player_home else opponent_team_score`
   - `get_away_goals() = opponent_team_score if is_player_home else player_team_score`

### Cross-System Flow Diagram

```mermaid
flowchart LR
    FIX["FixtureData (fixture_id, home_club_id, away_club_id)"] --> FM["FootballMatch (Team 0 = Player Club, Team 1 = Opponent)"]
    FM --> MM["MatchManager.start_match(home, away, dur, fixture_id, player_club_id, is_player_home)"]
    MM --> STATS["MatchStats (5-field identity + player_team_score / opponent_team_score)"]
    STATS --> MS["MatchSummary (HOME get_home_goals - get_away_goals AWAY + Career Pro result)"]
    STATS --> CM["CareerManager.apply_match_result (Transaction Orchestrator)"]
    CM --> CMS["CareerMatchSync (Career Pro stats/result/clean_sheet — venue-agnostic)"]
    CM --> CRS["CompetitionResultSync (validates 5-field identity vs FixtureData -> home_goals/away_goals)"]
```

---

## 5. Transaction Ownership & Ordered Commit Protocol

### Ownership Boundary
- **`CareerManager` (Sole Transaction Orchestrator)**: Owns the complete career match transaction — duplicate protection, pre-validation, snapshot staging, calling `AICompetitionSimulator`, calling `CareerMatchSync`, calling `CompetitionResultSync`, refreshing club contracts, persisting atomically via `SaveManager`, rolling back snapshots on any failure, and emitting signals.
- **`AICompetitionSimulator` (Pure Read-Only Simulator)**: Deterministic `MatchResultData` generator for non-user fixtures. Zero mutations to any repository or standings.
- **`CompetitionResultSync` (Authoritative Competition Writer ONLY)**: Validates `MatchResultData` (and 5-field `MatchStats` identity), enforces `processed_fixture_ids` single-application, applies matchweek batches to `CompetitionRepository`, bumps `version_counter`, and runs idempotent `reconcile_matchweek_state()`. **Does NOT call `CareerMatchSync`, `SaveManager`, or commit the complete career transaction.**

### Exact Transaction Ordering

```mermaid
sequenceDiagram
    participant MM as MatchManager
    participant CM as CareerManager (Transaction Owner)
    participant AIS as AICompetitionSimulator (Read-Only)
    participant CMS as CareerMatchSync
    participant CRS as CompetitionResultSync (Repo Writer)
    participant SM as SaveManager (v1)

    MM->>CM: apply_match_result(stats)
    Note over CM: 1. PRE_VALIDATE (duplicate checks + 5-field identity + fixture match)
    Note over CM: 2. STAGE_SNAPSHOT (deep copies of PlayerData, ClubMgmt, CompetitionRepo, _applied_match_ids)
    CM->>AIS: 3. simulate_matchweek_ai_fixtures(mw_fixtures, exclude=fixture_id)
    AIS-->>CM: Array[MatchResultData] (pure, zero mutations)
    CM->>CMS: 4. sync_match_to_career(player, stats, player_club)
    CMS-->>CM: summary (updates PlayerData in memory)
    CM->>CRS: 5. apply_matchweek_batch(competition_repo, [user_result] + ai_results)
    CRS-->>CM: batch_result (pre-validates all 4 -> writes once -> reconciles MW/season)
    Note over CM: 6. REFRESH_CLUB_MANAGEMENT (Career Pro value + contract status alerts)
    CM->>SM: 7. save_career(player, SAVE_PATH, mgmt_dict, comp_dict)
    alt Save Succeeds (ok == true)
        Note over CM: 8a. COMMITTED -> emit signals
    else Any Step 4-7 Fails (ok == false)
        Note over CM: 8b. ROLLBACK_SNAPSHOT -> restore PlayerData, ClubMgmt, CompetitionRepo, _applied_match_ids, stats.rewards_applied=false
    end
```
