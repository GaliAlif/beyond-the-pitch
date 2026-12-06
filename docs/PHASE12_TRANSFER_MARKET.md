# PHASE 12 — TRANSFER MARKET SYSTEM

**Project:** BEYOND THE PITCH  
**Engine:** Godot 4.4.1 (`GDScript`)  
**Scope:** Deterministic Market Repository, Multi-Criteria Browsing/Filtering/Sorting, O(1) Filter Cache, and Player Profiles

---

## 1. Overview & Authoritative Design

The Phase 12 Transfer Market is backed by a single deterministic repository (`TransferMarketRepository`) wrapping canonical `PlayerData` objects inside `TransferPlayerListing` records — eliminating competing attribute schemas and ensuring Career Pro (`"career_pro_01"`) shares one authoritative `PlayerData` reference across matches, career progression, contracts, and squad management.

### Key Files
- `scripts/career/transfer/transfer_player_listing.gd` (`TransferPlayerListing`)
- `scripts/career/transfer/transfer_market_filter.gd` (`TransferMarketFilter`)
- `scripts/career/transfer/transfer_market_repository.gd` (`TransferMarketRepository`)
- `scripts/career/transfer/transfer_market_system.gd` (`TransferMarketSystem`)
- `scripts/career/ui/transfer_market_view.gd` (`TransferMarketView`)

---

## 2. Deterministic Seeded Ecosystem

- Reads all 8 clubs from `res://data/clubs.json` across Tiers 1–3 (`garuda_youth_fc`, `persibaya_united`, `bandung_strikers`, `borneo_rangers`, `bali_harbor_sc`, `malacca_athletic`, `bangkok_dynamo`, `osaka_metro_fc`).
- Seeds a deterministic `RandomNumberGenerator` per club using an FNV-1a hash of `club_id`, generating **16 players per club (128 total players)** across a balanced squad template (`2 GK`, `5 DEF`, `4 MID`, `5 FWD`, including 2 youth prospects per club).
- Career Pro replaces the matching position slot in their starter club as `"career_pro_01"` while sharing the live `CareerManager.player` instance.
- **No random regeneration on market open**: player IDs (`<club_id>_<slot>`), names, attributes, potentials, and market valuations remain stable across market opens and save/load cycles.

---

## 3. Market Valuation & Availability

- **`TransferPlayerListing.compute_market_value(pd)`**: deterministic valuation curve driven by canonical `PlayerData.calculate_overall()`, age curve (peak multiplier ages 20–26, youth upside premium when `potential > overall`), position multiplier, and reputation scaling (rounded cleanly to \$50 increments, minimum \$500).
- **Availability States**:
  - `AVAILABLE` — open to transfer offers
  - `LISTED` — transfer-listed by owning club (triggers asking-price discount)
  - `NOT_FOR_SALE` — elite club stars blocked from transfer bids
  - `UNAVAILABLE` — temporarily unavailable

---

## 4. Search, Filter, Sort & O(1) Cache

`TransferMarketFilter` supports:
- Case-insensitive substring player name search (`search_name`)
- Exact position (`GK`, `CB`, `LB`, `RB`, `CDM`, `CM`, `CAM`, `LW`, `RW`, `ST`) and position group (`ALL`, `GK`, `DEF`, `MID`, `FWD`)
- Age bounds (`min_age`, `max_age`), OVR bounds (`min_ovr`, `max_ovr`), market value bounds (`min_value`, `max_value`)
- Availability flags (`only_available`, `only_listed`) and club inclusion/exclusion (`club_id_filter`, `exclude_club_id`)
- Deterministic sorting by `rating`, `age`, `value`, or `potential` (with stable OVR and `player_id` tie-breakers)

`TransferMarketSystem.browse_players(repo, filter)` caches results keyed by `(repo.version_counter, filter.get_cache_key())`. Any repository mutation increments `repo.version_counter` (`mark_dirty()`), giving O(1) cache invalidation with zero per-frame work.
