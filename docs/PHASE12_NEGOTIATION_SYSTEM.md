# PHASE 12 — TRANSFER NEGOTIATION & SQUAD MANAGEMENT

**Project:** BEYOND THE PITCH  
**Engine:** Godot 4.4.1 (`GDScript`)  
**Scope:** Multi-Stage Permanent Transfers, Club & Player AI Evaluation, Idempotent Financial Settlement, and Squad Management

---

## 1. Multi-Stage Permanent Transfer Workflow

Phase 12 implements complete permanent transfers (loans are intentionally out of scope for Phase 12).

### Key Files
- `scripts/career/negotiation/transfer_offer_data.gd` (`TransferOfferData`)
- `scripts/career/negotiation/transfer_negotiation_system.gd` (`TransferNegotiationSystem`)
- `scripts/career/squad/squad_management_system.gd` (`SquadManagementSystem`)
- `scripts/career/ui/negotiations_view.gd` (`NegotiationsView`)
- `scripts/career/ui/squad_management_view.gd` (`SquadManagementView`)

### Offer Lifecycle (`TransferOfferData.OfferStatus`)
`PENDING` -> `COUNTER_OFFER` / `ACCEPTED` / `REJECTED` / `WITHDRAWN` -> (Stage 2 personal terms) -> `COMPLETED`

Every negotiation round appends a structured entry (`actor`, `action`, `amount`, `note`, `date`) to `offer.negotiation_history`, persisted across saves.

---

## 2. Stage 1 — Deterministic Club Valuation & Counter-Offers

`TransferNegotiationSystem.compute_club_asking_price(...)` computes a deterministic valuation from:
- Player market value
- Remaining contract weeks (expiring contracts discount to `0.72x–0.86x`; long multi-year deals command `1.12x`)
- Squad role importance (`KEY_PLAYER: 1.24x` down to `BACKUP: 0.90x`)
- Transfer-listed discount (`0.85x`)
- Selling club `financial_health` (`0.92x–1.10x`)
- Young high-potential upside premium, capped by active `release_clause`

**Club Decision Thresholds:**
- `offered >= release_clause` or `offered >= 0.96 * asking` -> **`ACCEPTED`**
- `offered < 0.62 * asking` or `round_count >= 4` -> **`REJECTED`**
- `0.62 * asking <= offered < 0.96 * asking` -> **`COUNTER_OFFER`** (tapering slightly across rounds)

The buying club can submit a revised bid (`submit_revised_offer`), accept the club's counter-offer (`accept_counter_offer`), or withdraw (`withdraw_offer`).

---

## 3. Stage 2 — Player Personal Contract Negotiation

Once club fee is `ACCEPTED`, `evaluate_player_contract_offer(...)` evaluates proposed weekly wage, duration (1–5 seasons), squad role, release clause, and signing bonus against:
- Fair market wage & current wage
- Club reputation delta (`buyer_rep - max(seller_rep, player_rep)`)
- Squad role satisfaction for high-OVR players
- Contract duration comfort & amortized signing bonus

---

## 4. Stage 3 — Atomic & Idempotent Transfer Completion

`complete_transfer(...)` guarantees transactional safety:
1. **Active-Match Guard**: blocked if `is_match_active == true`.
2. **Idempotency Guard**: generates/checks `tx_id = "tx_complete_<transfer_id>"` against `repo.processed_tx_ids`. Re-executing `complete_transfer()` (even after save/load!) returns `already_processed: true` with zero duplicate financial charges or squad mutations.
3. **Financial Checks**: verifies `fee + signing_bonus <= buyer.transfer_budget` and `buyer_wage_bill + proposed_wage <= buyer.wage_budget`.
4. **Atomic Settlement**:
   - Deducts `fee + signing_bonus` from buying club `transfer_budget`
   - Credits `fee` to selling club `transfer_budget`
   - Transfers single-club ownership (`listing.club_id` + `listing.player_data.current_club_id`), allocates a free shirt number, clears transfer-listed flag
   - Terminates old selling-club contract and creates the new active buying-club contract
   - Marks offer `COMPLETED`, withdraws any competing open offers for the same player, and logs `repo.transfer_history`

---

## 5. Squad Management & Active-Match Safety

`SquadManagementSystem` provides:
- Full squad overview: squad size, availability, squad average OVR, Starting XI OVR, average age, expiring contract count, position groups (`GK`, `DEF`, `MID`, `FWD`), recommended depth & shortage diagnostics, and club financial summary.
- Deterministic Starting XI (best available GK + Career Pro + top 9 outfielders by OVR & role priority) and substitutes.
- Squad actions: role assignment (`assign_squad_role`), youth promotion (`promote_youth_player`), transfer listing toggle (`set_transfer_listed`), signing registration (`register_new_signing` with duplicate/two-club prevention), and player removal (`remove_transferred_player`).
- All mutating actions enforce the active-match lock (`CareerManager.is_match_active()`).
