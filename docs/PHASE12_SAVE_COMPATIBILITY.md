# PHASE 12 — SAVE COMPATIBILITY & INTEGRITY REPORT

**Project:** BEYOND THE PITCH  
**Engine:** Godot 4.4.1 (`GDScript`)  
**Save Schema:** `SaveManager.SAVE_VERSION = 1` (Preserved — Zero Breaking Changes)

---

## 1. Backward Compatibility Strategy (`SAVE_VERSION = 1`)

Phase 12 preserves `SaveManager.SAVE_VERSION = 1` and all existing `player` JSON keys untouched. All Phase 12 club management state is persisted inside an optional root-level `"club_management"` dictionary:

```json
{
  "save_version": 1,
  "game": "Beyond the Pitch",
  "saved_at_unix": 1733480000,
  "player": { "... canonical PlayerData fields (unchanged) ..." },
  "club_management": {
    "schema_version": 1,
    "next_contract_seq": 130,
    "next_offer_seq": 3,
    "next_tx_seq": 2,
    "clubs": { "... budgets, wage_budget, reputation, financial_health ..." },
    "players": [ "... 128 TransferPlayerListing entries (Career Pro references canonical player) ..." ],
    "contracts": [ "... active, expiring, expired, and terminated ContractData records ..." ],
    "active_contract_by_player": { "player_id": "contract_id" },
    "offers": [ "... open, counter, accepted, rejected, withdrawn, completed offers + histories ..." ],
    "transfer_history": [ "..." ],
    "contract_history": [ "..." ],
    "processed_tx_ids": { "tx_complete_trf_0001": { "..." } }
  }
}
```

### Zero State Divergence for Career Pro
When serializing `TransferPlayerListing` where `is_career_pro == true`, `to_dict()` omits duplicating `player_data`. On `TransferMarketRepository.from_dict(data, career_pro_ref)`, Career Pro's listing binds directly to the deserialized `CareerManager.player` instance, guaranteeing one authoritative `PlayerData` object across the entire application.

---

## 2. Verified Compatibility Scenarios

All scenarios below are verified by automated tests in `tests/unit/test_phase12_management.gd` and `tests/runtime/test_phase12_management_qa.gd`:

| Scenario | Expected Behavior | Verified |
| --- | --- | --- |
| **Legacy Pre-Phase-12 v1 Save** (no `"club_management"` block) | Loads `PlayerData` with zero errors; `CareerManager` deterministically initializes clubs, squads, contracts, and market for the player's current club/season/week. | PASS |
| **Full Phase 12 Round-Trip Save/Load** | Persists club budgets, wage bills, all 128 players, new signings, renewed/terminated contracts, offers, negotiation histories, transfer/contract histories, and `processed_tx_ids`. | PASS |
| **Interrupted Negotiation Recovery** | An offer saved mid-`COUNTER_OFFER` restores exact round count, counter fee, and negotiation history, and can be accepted and completed cleanly after reload. | PASS |
| **Cross-Reload Financial Idempotency** | Re-attempting `complete_transfer_deal()` on an already-completed transfer after save/reload returns `already_processed: true` with zero duplicate budget deductions or squad duplicates. | PASS |
| **Corrupted Primary Save Recovery** | Corrupt JSON written to `user://career_save.json` automatically recovers from `user://career_save.bak` (`recovered_from_backup: true`). | PASS |
| **Future Save Version Rejection** | Save payload with `"save_version": 99` is safely rejected (`ok: false`) without crashing or corrupting state. | PASS |
| **Existing Caller Signature Compatibility** | `SaveManager.save_career(player)` and `SaveManager.save_career(player, path)` continue working with optional default `club_management: Dictionary = {}`. | PASS |
| **Pre-Mutation Atomicity Guard (Final Gate Audit)** | `TransferNegotiationSystem.complete_transfer()` validates `fee > 0`, `weekly_wage > 0`, `duration_seasons in 1..5`, `release_clause >= 0`, `signing_bonus >= 0` BEFORE recording `tx_id` or mutating budgets/ownership, preventing partial writes even on malformed save payloads. | PASS |

---

## 3. Final Gate Verification Summary

- Verified across the unbroken 26-suite Phases 1–12 gate (`966 / 966` passing assertions), including `tests/test_runner.gd` (`26/26`), `tests/unit/test_phase10_career_integration.gd` (`39/39`), `tests/unit/test_phase12_management.gd` (`106/106`), `tests/runtime_e2e_qa.tscn` (`50/50`), and `tests/runtime/test_phase12_management_qa.tscn` (`48/48`).
- `SaveManager.SAVE_VERSION = 1` remains strictly unchanged.
