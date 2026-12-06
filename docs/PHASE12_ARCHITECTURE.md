# PHASE 12 — ARCHITECTURE AUDIT & SYSTEM DESIGN

**Project:** BEYOND THE PITCH  
**Engine:** Godot 4.4.1 (`GDScript`)  
**Scope:** Transfer Market, Contracts, Multi-Stage Negotiations, Squad Management & Career Club Integration

---

## 1. Pre-Implementation Architecture Audit

### Inspected Existing Systems
| Existing Component | File | Reusable Capabilities | Constraints / Preservation Rules |
|---|---|---|---|
| **Player Schema** | `scripts/player/player_data.gd` | Authoritative 17-attribute `PlayerData` resource, `POSITIONS`, `ATTRIBUTE_GROUPS`, `POSITION_WEIGHTS`, `calculate_overall()`, `potential`, `reputation`, `to_dict()` / `from_dict()` | Must be reused directly by all transfer/squad listings; zero second competing player attribute schema |
| **Club Database** | `data/clubs.json` | 8 clubs across 3 tiers (`garuda_youth_fc` → `osaka_metro_fc`) with `id`, `name`, `short_name`, `league`, `tier`, `rating`, `weekly_wage`, colors, stadium | Use this deterministic 8-club ecosystem directly rather than fabricating a huge fictional world |
| **Career Owner** | `scripts/autoload/career_manager.gd` | Authoritative owner of `player`, `clubs`, training, recovery, `apply_match_result()`, `add_news()`, save/load orchestration | Preserve all existing signals, methods, Phase 10 `CareerMatchSync`, and match reward idempotency |
| **Save System** | `scripts/autoload/save_manager.gd` | `SAVE_VERSION = 1`, `.bak` backup recovery, strict JSON validation, legacy v1 migration support | Preserve `SAVE_VERSION = 1`; store Phase 12 data in optional root `"club_management"` block so legacy saves load cleanly with deterministic defaults |
| **Match Roster** | `scripts/match/team_roster.gd` | `build_for_club()` constructs 11 starters + 5 subs with unique IDs and Career Pro `PlayerData` reference | Preserve exact `build_for_club()` signature & 11v11 validation invariants; never mutate rosters during an active match |
| **Match Lifecycle** | `scripts/autoload/match_manager.gd` | `MatchState` (`IDLE`, `KICKOFF`, `PLAYING`, `GOAL_CELEBRATION`, `PAUSED`, `HALF_TIME`, `SET_PIECE`, `FULL_TIME`) | Used to enforce active-match safety guard blocking squad/transfer mutations while a match is running |
| **Dashboard UI** | `scenes/career/career_dashboard.tscn`, `scripts/career/career_dashboard.gd` | Top HUD + left `NavPanel/NavVBox` + right `ContentPanel/ContentStack` using `retro_theme.tres` | Preserve all existing node paths (`ProfileBtn`, `TrainingBtn`, `MatchdayBtn`, `NewsBtn`, `SaveBtn`, `MenuBtn`, `TopHUD/*`) for 100% test compatibility |

---

## 2. Authoritative Phase 12 Architecture Map

All core Phase 12 gameplay logic is implemented as pure, deterministic, autoload-free GDScript classes (directly runnable in headless unit tests with zero scene/autoload coupling), orchestrated by `CareerManager` at runtime:

```text
CareerManager (Autoload — Authoritative Career State Owner)
 └── management_repo: TransferMarketRepository (Single Authoritative Ecosystem State)
      ├── clubs_by_id: Dictionary          (Club finances, transfer/wage budgets, reputation, roster IDs)
      ├── players_by_id: Dictionary        (TransferPlayerListing wrapping real PlayerData — single player registry)
      ├── contracts_by_id: Dictionary      (ContractData registry + active_contract_by_player index)
      ├── offers_by_id: Dictionary         (TransferOfferData multi-stage negotiation registry)
      ├── transfer_history: Array          (Completed permanent transfers)
      ├── contract_history: Array          (Signed/renewed/terminated contract audit log)
      └── processed_tx_ids: Dictionary     (Idempotent financial & transfer transaction log)

Stateless / Pure Domain Services (Operate on TransferMarketRepository):
 ├── scripts/career/transfer/
 │    ├── transfer_player_listing.gd       (TransferPlayerListing — wraps PlayerData + club/value/role/availability)
 │    ├── transfer_market_filter.gd        (TransferMarketFilter — search/filter/sort spec + cache key)
 │    ├── transfer_market_repository.gd    (TransferMarketRepository — deterministic seeded DB + serialization)
 │    └── transfer_market_system.gd        (TransferMarketSystem — cached browse/filter/sort + valuation)
 ├── scripts/career/contracts/
 │    ├── contract_data.gd                 (ContractData — ACTIVE/EXPIRING/EXPIRED/NEGOTIATING/TERMINATED + validation)
 │    └── contract_management_system.gd    (ContractManagementSystem — creation, renewal, wage bill, expiry alerts)
 ├── scripts/career/negotiation/
 │    ├── transfer_offer_data.gd           (TransferOfferData — PENDING/ACCEPTED/REJECTED/COUNTER_OFFER/WITHDRAWN/COMPLETED)
 │    └── transfer_negotiation_system.gd   (TransferNegotiationSystem — deterministic club + player eval + idempotent completion)
 └── scripts/career/squad/
      └── squad_management_system.gd       (SquadManagementSystem — depth, shortages, roles, XI/subs, active-match guard)

On-Demand UI Views (Mounted in CareerDashboard ContentStack — Zero Per-Frame Polling):
 └── scripts/career/ui/
      ├── transfer_market_view.gd          (Search, filters, sort, player cards, detail inspector, Make Offer)
      ├── contracts_view.gd                (Active/expiring contracts, wage budget, renewal proposal)
      ├── negotiations_view.gd             (Offers list, history log, counter-offer, contract signing & completion)
      └── squad_management_view.gd         (Finances, depth/shortages, position groups, roles, youth promo, listing)
```

---

## 3. Core Invariants & Safety Guarantees

1. **Single Authoritative Player Ownership:** Every player exists once in `players_by_id` with a stable deterministic ID (Career Pro: `"career_pro_01"`; club players: `"<club_id>_<slot>"`). A player can belong to at most one club at any instant; cross-club registration automatically verifies absence of duplicates.
2. **Single Active Contract Invariant:** `active_contract_by_player` enforces strictly `<= 1` active/expiring/negotiating contract per player. Creating a new active contract requires terminating/superseding any existing active contract atomically.
3. **Idempotent Financial & Transfer Transactions:** Every transfer completion and signing bonus carries a deterministic `transaction_id` stored in `processed_tx_ids` (persisted across save/reload). Re-invoking completion on an already-processed transaction returns safely with `already_processed = true` without double-charging or duplicating squad entries.
4. **Non-Negative Finances:** Transfer fees, signing bonuses, transfer budgets, and weekly wages are strictly validated (`>= 0`); clubs cannot complete transfers exceeding available `transfer_budget` or exceeding `wage_budget`.
5. **Active-Match Roster Lock:** `SquadManagementSystem` and `TransferNegotiationSystem` reject roster-mutating operations (signing registration, player removal, transfer completion, youth promotion) whenever `MatchManager.state` is active (anything other than `IDLE` or `FULL_TIME`).
6. **Zero Match-Loop Overhead:** All Phase 12 systems execute strictly on demand (dashboard navigation, user actions, post-match week rollover), adding **0 µs/frame** during live 11v11 match physics.
7. **`SAVE_VERSION = 1` Compatibility:** Persisted inside root `"club_management"` in `user://career_save.json`. Pre-Phase-12 saves without `"club_management"` initialize deterministically from `clubs.json` + loaded `PlayerData` with zero data loss.
