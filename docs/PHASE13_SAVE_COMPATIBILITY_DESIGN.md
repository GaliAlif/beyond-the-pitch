# PHASE 13 — SAVE COMPATIBILITY & ATOMIC PERSISTENCE DESIGN (REVISION 3)

**Status:** `READY FOR USER APPROVAL` *(Design Specification Only — `SaveManager` NOT Modified)*  
**Save Schema:** `SaveManager.SAVE_VERSION = 1` (Strictly Preserved — Zero Breaking Changes)  
**Verified Baseline Commit:** `main` @ `d1c5ba4277fb7958b84159c513c9518fc1dbf032`

---

## 1. Backward-Compatible Schema (`SAVE_VERSION = 1`)

Phase 13 adds a single optional root `"competitions"` dictionary alongside `"player"` and `"club_management"`, keeping `SaveManager.SAVE_VERSION = 1` and all existing 1–3 argument `save_career()` callers intact:

```json
{
  "save_version": 1,
  "game": "Beyond the Pitch",
  "saved_at_unix": 1733490000,
  "player": { "... canonical PlayerData (week 1..20, season >= 1, applied_match_ids) ..." },
  "club_management": { "... Phase 12 TransferMarketRepository (8 clubs with preserved tier metadata, 128 players, contracts, offers, processed_tx_ids) ..." },
  "competitions": {
    "schema_version": 1,
    "active_season_key": "nusantara_championship_s01",
    "competitions": [ { "... unified 8-club double round-robin, promotion_relegation_enabled: false ..." } ],
    "seasons": [ { "... SeasonData (14 matchweeks; status COMPLETED during Weeks 15-20 offseason) ..." } ],
    "fixtures": [ { "... 56 FixtureData entries with embedded MatchResultData when COMPLETED ..." } ],
    "season_history": [ { "... archived season summaries ..." } ],
    "processed_fixture_ids": {
      "fix_s01_nusantara_championship_w01_garuda_youth_fc_vs_persibaya_united": {
        "home_goals": 2,
        "away_goals": 1,
        "played_by_user": true,
        "date": "S1 W1"
      }
    }
  }
}
```

### Authoritative vs. Derived Data
- **Authoritative (Persisted)**: `PlayerData` (`"player"`), `TransferMarketRepository` (`"club_management"`), `CompetitionRepository` (`"competitions"` — competitions, seasons, fixtures, completed `MatchResultData`, `season_history`, `processed_fixture_ids`).
- **Strictly Derived (Never Persisted)**: `LeagueTableData` standings rows (recalculated deterministically on demand from completed `FixtureData`).

---

## 2. `CareerManager` Transaction Ownership & Ordered Commit Protocol

`CareerManager` is the **sole orchestration owner** for the complete career match transaction (`apply_match_result(stats)`). `CompetitionResultSync` writes strictly to `CompetitionRepository` and never calls `CareerMatchSync` or `SaveManager`. `AICompetitionSimulator` is strictly read-only.

### Exact 8-Step Transaction Order
1. **`PRE_VALIDATE`** (`CareerManager`):
   - Duplicate guard across `stats.rewards_applied`, `_applied_match_ids`, `player.has_applied_match(match_key)`, and `competition_repo.has_processed_fixture(stats.fixture_id)`.
   - 5-field `MatchStats.validate_fixture_identity()` check (`fixture_id`, `home_club_id`, `away_club_id`, `player_club_id`, `is_player_home` distinctness & agreement).
   - Cross-check `stats.home_club_id == fixture.home_club_id` and `stats.away_club_id == fixture.away_club_id`.
2. **`STAGE_SNAPSHOT`** (`CareerManager`):
   - Deep snapshots of `player.to_dict()`, `management_repo.to_dict()`, `competition_repo.to_dict()`, and `_applied_match_ids.duplicate(true)`.
3. **`SIMULATE_AI_MATCHWEEK`** (`AICompetitionSimulator` — pure read-only):
   - Generates deterministic `Array[MatchResultData]` for remaining `SCHEDULED` AI fixtures in the matchweek (zero state mutation).
4. **`APPLY_CAREER_SYNC`** (`CareerMatchSync` — in-memory):
   - Computes rating, bounded development, Career Pro stats (venue-agnostic), progression, milestones, records `match_key` in `player.applied_match_ids`, and advances `player.week`.
5. **`APPLY_COMPETITION_BATCH`** (`CompetitionResultSync` — sole competition writer):
   - Pre-validates ALL `[user_result] + ai_results` before mutating any fixture; atomically marks fixtures `COMPLETED`, records `processed_fixture_ids`, bumps `competition_repo.version_counter` (invalidating derived standings), and runs `reconcile_matchweek_state()` (transitioning `MW 14` completion → `SeasonData.COMPLETED` for Weeks 15–20 Offseason).
6. **`REFRESH_CLUB_MANAGEMENT`** (`CareerManager` + `ContractManagementSystem`):
   - Syncs Career Pro market value and refreshes contract expiration alerts.
7. **`PERSIST_ATOMIC_SAVE`** (`SaveManager`):
   - Single `SaveManager.save_career(player, SaveManager.SAVE_PATH, management_repo.to_dict(), competition_repo.to_dict())` (writes previous valid save to `.bak` first).
8. **`COMMITTED` or `ROLLBACK_SNAPSHOT`** (`CareerManager`):
   - On `save_res.ok == true`: emit signals (`match_rewards_applied`, `player_updated`, `management_updated`, `competition_updated`).
   - On ANY failure in steps 4–7: restore `player`, `management_repo`, `competition_repo`, and `_applied_match_ids` from staged snapshots, reset `stats.rewards_applied = false`, and return explicit error (zero partial memory or disk state!).

---

## 3. Offseason (`Weeks 15–20`) & Legacy Save Compatibility (`SAVE_VERSION = 1`)

| Save / Recovery Scenario | Behavior |
| :--- | :--- |
| **Legacy Pre-Phase-10 / Phase 10 / Phase 12 v1 Save at `Week 1..14`** | `"competitions"` absent → loads `PlayerData` (+ `club_management` if Phase 12) untouched, initializes unified 8-club `SeasonData` (`56` fixtures, `IN_PROGRESS`) for `player.season`. |
| **Legacy v1 Save at `Week 15..20`** | `"competitions"` absent → loads `PlayerData` (+ `club_management`) untouched, enters `OFFSEASON` (`SeasonData.COMPLETED`) cleanly for Weeks 15–20 until Week 20 rolls over into Season `player.season + 1` Week `1`. |
| **Phase 13 Save During League (`Weeks 1–14`)** | Restores active `SeasonData`, `FixtureData`, `MatchResultData`, `processed_fixture_ids`; recalculates standings deterministically; runs idempotent `reconcile_matchweek_state()`. |
| **Phase 13 Save During Offseason (`Weeks 15–20`)** | Restores `SeasonData.COMPLETED`, `season_history`, and `player.week` (`15..20`); `advance_offseason_week()` persists each week and rolls over at Week 20 → Season `N+1` Week `1` atomically. |
| **Save Write Failure During Match Commit** | `ROLLBACK_SNAPSHOT` reverts in-memory `PlayerData`, `TransferMarketRepository`, and `CompetitionRepository` identically to pre-match state; `stats.rewards_applied = false`. |
| **Corrupted Primary JSON** | `SaveManager` automatically recovers prior valid save from `user://career_save.bak` (`recovered_from_backup = true`). |
| **Future `save_version = 99`** | Rejected cleanly (`ok = false`), zero state mutation. |
