# PHASE 12 — CONTRACT MANAGEMENT SYSTEM

**Project:** BEYOND THE PITCH  
**Engine:** Godot 4.4.1 (`GDScript`)  
**Scope:** Contract Lifecycle, Validation, Renewals, Wage Bill Tracking & Expiration Alerts

---

## 1. Architecture & Data Model

Contracts are modeled as first-class `ContractData` records owned by `TransferMarketRepository` and managed exclusively through `ContractManagementSystem` and the `CareerManager` facade.

### Key Files
- `scripts/career/contracts/contract_data.gd` (`ContractData`)
- `scripts/career/contracts/contract_management_system.gd` (`ContractManagementSystem`)
- `scripts/career/ui/contracts_view.gd` (`ContractsView`)

### Contract Fields
- `contract_id` (unique sequential ID `ctr_0001`, ...)
- `player_id`, `club_id`
- `start_season`, `start_week`, `expiration_season`, `expiration_week`, `duration_seasons` (1–5 seasons; `WEEKS_PER_SEASON = 20`)
- `weekly_wage` (> 0)
- `squad_role` (`KEY_PLAYER`, `IMPORTANT_PLAYER`, `REGULAR_STARTER`, `ROTATION`, `BACKUP`, `YOUTH_PROSPECT`)
- `release_clause` (>= 0), `signing_bonus` (>= 0)
- `status`: `ACTIVE`, `EXPIRING`, `EXPIRED`, `NEGOTIATING`, `TERMINATED`

---

## 2. Validation & Single-Active-Contract Integrity

- `ContractData.validate()` strictly rejects empty IDs, non-positive weekly wages, invalid duration (< 1 or > 5 seasons), negative release clauses or signing bonuses, and expiration dates `<=` start date.
- `ContractManagementSystem.create_contract(..., replace_existing = false)` enforces **at most one active contract per player**. When renewing or completing a transfer (`replace_existing = true`), the superseded contract is atomically marked `TERMINATED` and recorded in `repo.contract_history` before activating the replacement.

---

## 3. Renewal Evaluation & Financial Rules

`ContractManagementSystem.evaluate_renewal_proposal(...)` evaluates proposals deterministically based on:
- Fair market wage for player OVR & role (`TransferPlayerListing.compute_fair_weekly_wage()`) vs current weekly wage
- Squad role change (role demotions raise wage demand; promotions allow flexibility)
- Contract length premium for young high-potential prospects (`age <= 22`, `duration >= 4`)
- High release clause compensation (`clause > 2.2x market_value`)
- Signing bonus amortized across contract weeks (`signing_bonus / (duration * 20)`)

Before accepting a renewal, `renew_contract(...)` enforces:
1. Active-match mutation lock (`CareerManager.is_match_active()` blocks changes mid-match)
2. Club weekly wage budget ceiling (`current_bill - old_wage + proposed_wage <= wage_budget`)
3. Club transfer budget availability for `signing_bonus`

---

## 4. Expiration Tracking & Alerts

- Each club initializes deterministically with 2 contracts approaching expiration (`EXPIRING`, within 12 weeks) so contract renewal management is immediately actionable.
- `ContractManagementSystem.refresh_contract_statuses(repo, season, week, club_id)` transitions `ACTIVE -> EXPIRING` (`remaining_weeks <= 12`) and `EXPIRING -> EXPIRED` (`remaining_weeks <= 0`), returning structured alert records.
- `CareerManager.apply_match_result()` refreshes contract statuses post-match and posts Career News notifications whenever a club contract newly enters `EXPIRING` or `EXPIRED` status, while `CareerDashboard` displays a live alert badge (`CONTRACTS (N!)`).
