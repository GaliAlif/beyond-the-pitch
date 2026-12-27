class_name SquadManagementSystem
extends RefCounted

## Phase 12 Squad Management System.
## Manages complete club squad overview, position grouping (GK/DEF/MID/FWD),
## starting XI vs substitutes selection, squad roles, depth & shortage diagnostics,
## financial overview, youth promotion, transfer-listing, registration, removal,
## duplicate/two-club prevention, and active-match mutation locking.
## Pure, deterministic, autoload-free.

const RECOMMENDED_DEPTH: Dictionary = {
	"GK": 2,
	"DEF": 5,
	"MID": 4,
	"FWD": 4
}

const MIN_LEGAL_SQUAD_SIZE: int = 11
const MIN_OPERATIONAL_SQUAD_SIZE: int = 12
const MIN_GOALKEEPERS: int = 1

const ERR_REPO_UNINITIALIZED: String = "ERR_REPO_UNINITIALIZED"
const ERR_CLUB_NOT_FOUND: String = "ERR_CLUB_NOT_FOUND"
const ERR_INSUFFICIENT_PLAYERS: String = "ERR_INSUFFICIENT_PLAYERS"
const ERR_NO_GOALKEEPER: String = "ERR_NO_GOALKEEPER"
const ERR_SELLING_CLUB_MIN_SQUAD: String = "ERR_SELLING_CLUB_MIN_SQUAD"
const ERR_SELLING_CLUB_MIN_GK: String = "ERR_SELLING_CLUB_MIN_GK"


## Evaluates a club's squad integrity without mutating repository state.
## Distinguishes LEGAL (matchday eligibility: >= 11 available players, >= 1 available GK)
## from OPERATIONAL (transfer settlement floor: >= 12 available players, >= 1 available GK).
## Deduplicates player_ids, excludes invalid/unavailable/transferred-out listings,
## and supports optional post-departure simulation via exclude_player_id.
static func evaluate_squad_integrity(
	repo: TransferMarketRepository,
	club_id: String,
	exclude_player_id: String = ""
) -> Dictionary:
	if repo == null or not repo.is_initialized:
		return {
			"ok": false,
			"is_legal": false,
			"is_operational": false,
			"available_players": 0,
			"available_gks": 0,
			"duplicate_ids_skipped": 0,
			"invalid_listings_skipped": 0,
			"legal_error_codes": [ERR_REPO_UNINITIALIZED],
			"legal_errors": ["Transfer repository is not initialized."],
			"operational_error_codes": [ERR_REPO_UNINITIALIZED],
			"operational_errors": ["Transfer repository is not initialized."]
		}
	if club_id.is_empty() or not repo.has_club(club_id):
		return {
			"ok": false,
			"is_legal": false,
			"is_operational": false,
			"available_players": 0,
			"available_gks": 0,
			"duplicate_ids_skipped": 0,
			"invalid_listings_skipped": 0,
			"legal_error_codes": [ERR_CLUB_NOT_FOUND],
			"legal_errors": ["Club '%s' not found." % club_id],
			"operational_error_codes": [ERR_CLUB_NOT_FOUND],
			"operational_errors": ["Club '%s' not found." % club_id]
		}

	var seen_ids: Dictionary = {}
	var available_players: int = 0
	var available_gks: int = 0
	var duplicate_skips: int = 0
	var invalid_skips: int = 0

	for key in repo.players_by_id.keys():
		var listing: TransferPlayerListing = repo.players_by_id[key] as TransferPlayerListing
		if listing == null:
			invalid_skips += 1
			continue
		if listing.club_id != club_id:
			continue
		if not exclude_player_id.is_empty() and listing.player_id == exclude_player_id:
			continue
		if listing.player_id.is_empty():
			invalid_skips += 1
			continue
		if seen_ids.has(listing.player_id):
			duplicate_skips += 1
			continue
		seen_ids[listing.player_id] = true

		if listing.player_data == null or not bool(listing.validate().get("ok", false)):
			invalid_skips += 1
			continue
		if not listing.is_available or listing.availability == TransferPlayerListing.Availability.UNAVAILABLE:
			continue

		available_players += 1
		if listing.get_position() == "GK":
			available_gks += 1

	var legal_codes: Array[String] = []
	var legal_errs: Array[String] = []
	if available_players < MIN_LEGAL_SQUAD_SIZE:
		legal_codes.append(ERR_INSUFFICIENT_PLAYERS)
		legal_errs.append("Club '%s' has only %d available players (minimum %d required for a legal matchday squad)." % [
			club_id, available_players, MIN_LEGAL_SQUAD_SIZE
		])
	if available_gks < MIN_GOALKEEPERS:
		legal_codes.append(ERR_NO_GOALKEEPER)
		legal_errs.append("Club '%s' has %d available goalkeepers (minimum %d required)." % [
			club_id, available_gks, MIN_GOALKEEPERS
		])

	var op_codes: Array[String] = []
	var op_errs: Array[String] = []
	if available_players < MIN_OPERATIONAL_SQUAD_SIZE:
		op_codes.append(ERR_SELLING_CLUB_MIN_SQUAD)
		op_errs.append("Club '%s' would have %d available players (minimum operational threshold of %d required)." % [
			club_id, available_players, MIN_OPERATIONAL_SQUAD_SIZE
		])
	if available_gks < MIN_GOALKEEPERS:
		op_codes.append(ERR_SELLING_CLUB_MIN_GK)
		op_errs.append("Club '%s' would have %d available goalkeepers (minimum %d required)." % [
			club_id, available_gks, MIN_GOALKEEPERS
		])

	var is_legal: bool = legal_codes.is_empty()
	var is_operational: bool = op_codes.is_empty()
	return {
		"ok": is_legal,
		"is_legal": is_legal,
		"is_operational": is_operational,
		"available_players": available_players,
		"available_gks": available_gks,
		"duplicate_ids_skipped": duplicate_skips,
		"invalid_listings_skipped": invalid_skips,
		"legal_error_codes": legal_codes,
		"legal_errors": legal_errs,
		"operational_error_codes": op_codes,
		"operational_errors": op_errs
	}


## Validates that removing or selling departing_player_id keeps club_id at or above the
## operational threshold (>= 12 available registered players and >= 1 available GK).
static func validate_selling_club_after_departure(
	repo: TransferMarketRepository,
	club_id: String,
	departing_player_id: String
) -> Dictionary:
	var post: Dictionary = evaluate_squad_integrity(repo, club_id, departing_player_id)
	var op_codes: Array = post.get("operational_error_codes", []) as Array
	var op_errs: Array = post.get("operational_errors", []) as Array
	if not bool(post.get("is_operational", false)):
		var primary_code: String = str(op_codes[0]) if not op_codes.is_empty() else ERR_SELLING_CLUB_MIN_SQUAD
		var primary_err: String = str(op_errs[0]) if not op_errs.is_empty() else "Club would fall below minimum operational squad."
		return {
			"ok": false,
			"error_code": primary_code,
			"error_codes": op_codes,
			"error": primary_err,
			"post_available_players": int(post.get("available_players", 0)),
			"post_available_gks": int(post.get("available_gks", 0))
		}
	return {
		"ok": true,
		"error_code": "",
		"error_codes": [],
		"error": "",
		"post_available_players": int(post.get("available_players", 0)),
		"post_available_gks": int(post.get("available_gks", 0))
	}


static func get_squad_overview(
	repo: TransferMarketRepository,
	club_id: String,
	current_season: int = 1,
	current_week: int = 1
) -> Dictionary:
	if repo == null or not repo.has_club(club_id):
		return {}

	var club: Dictionary = repo.get_club(club_id)
	var players: Array[TransferPlayerListing] = repo.get_club_players(club_id)
	var groups: Dictionary = {"GK": [], "DEF": [], "MID": [], "FWD": []}

	var ovr_sum: int = 0
	var age_sum: int = 0
	var available_count: int = 0
	var expiring_count: int = 0

	for p in players:
		var grp: String = TransferPlayerListing.get_position_group(p.get_position())
		(groups[grp] as Array).append(p)
		ovr_sum += p.get_overall()
		age_sum += p.get_age()
		if p.is_available:
			available_count += 1
		var c: ContractData = repo.get_active_contract(p.player_id)
		if c != null and (c.status == ContractData.ContractStatus.EXPIRING or c.status == ContractData.ContractStatus.EXPIRED or c.get_remaining_weeks(current_season, current_week) <= ContractData.EXPIRING_THRESHOLD_WEEKS):
			expiring_count += 1

	var lineup: Dictionary = compute_starting_xi_and_subs(players)
	var starters: Array = lineup["starters"]
	var subs: Array = lineup["substitutes"]

	var starter_ovr_sum: int = 0
	for s in starters:
		starter_ovr_sum += (s as TransferPlayerListing).get_overall()
	var xi_rating: float = (float(starter_ovr_sum) / float(starters.size())) if not starters.is_empty() else 0.0
	var squad_rating: float = (float(ovr_sum) / float(players.size())) if not players.is_empty() else 0.0
	var avg_age: float = (float(age_sum) / float(players.size())) if not players.is_empty() else 0.0

	var depth: Dictionary = {}
	var shortages: Array[String] = []
	for grp_key in ["GK", "DEF", "MID", "FWD"]:
		var cnt: int = (groups[grp_key] as Array).size()
		var rec: int = int(RECOMMENDED_DEPTH[grp_key])
		depth[grp_key] = {"count": cnt, "recommended": rec, "shortage": maxi(0, rec - cnt)}
		if cnt < rec:
			shortages.append("%s (%d/%d)" % [grp_key, cnt, rec])

	var wage_bill: int = repo.compute_club_weekly_wage_bill(club_id)
	var wage_budget: int = int(club.get("wage_budget", 0))

	return {
		"club_id": club_id,
		"club_name": str(club.get("name", club_id)),
		"short_name": str(club.get("short_name", "")),
		"league": str(club.get("league", "")),
		"reputation": int(club.get("reputation", 40)),
		"transfer_budget": int(club.get("transfer_budget", 0)),
		"wage_budget": wage_budget,
		"weekly_wage_bill": wage_bill,
		"wage_remaining": wage_budget - wage_bill,
		"squad_size": players.size(),
		"available_count": available_count,
		"expiring_contracts": expiring_count,
		"squad_rating": snappedf(squad_rating, 0.1),
		"starting_xi_rating": snappedf(xi_rating, 0.1),
		"average_age": snappedf(avg_age, 0.1),
		"players": players,
		"groups": groups,
		"starters": starters,
		"substitutes": subs,
		"depth": depth,
		"shortages": shortages
	}


static func compute_starting_xi_and_subs(players: Array[TransferPlayerListing]) -> Dictionary:
	var starters: Array[TransferPlayerListing] = []
	var subs: Array[TransferPlayerListing] = []
	var used_ids: Dictionary = {}

	# Always pick best available GK first
	var best_gk: TransferPlayerListing = null
	for p in players:
		if p.get_position() == "GK" and p.is_available:
			if best_gk == null or p.get_overall() > best_gk.get_overall():
				best_gk = p
	if best_gk != null:
		starters.append(best_gk)
		used_ids[best_gk.player_id] = true

	# Include Career Pro in Starting XI when available and not already added
	for p in players:
		if p.is_career_pro and p.is_available and not used_ids.has(p.player_id) and starters.size() < 11:
			starters.append(p)
			used_ids[p.player_id] = true

	# Fill remaining outfield slots by highest OVR + squad role priority
	var outfield: Array[TransferPlayerListing] = []
	for p in players:
		if used_ids.has(p.player_id) or not p.is_available:
			continue
		if p.get_position() == "GK" and best_gk != null:
			continue
		outfield.append(p)

	outfield.sort_custom(func(a: TransferPlayerListing, b: TransferPlayerListing) -> bool:
		var sa: int = a.get_overall() * 10 - a.squad_role * 4
		var sb: int = b.get_overall() * 10 - b.squad_role * 4
		if sa != sb:
			return sa > sb
		return a.player_id < b.player_id
	)

	for p in outfield:
		if starters.size() < 11:
			starters.append(p)
			used_ids[p.player_id] = true
		else:
			subs.append(p)

	# Add remaining players (backup GKs or unavailable) to substitutes/reserves
	for p in players:
		if not used_ids.has(p.player_id) and not subs.has(p):
			subs.append(p)

	return {"starters": starters, "substitutes": subs}


static func assign_squad_role(
	repo: TransferMarketRepository,
	club_id: String,
	player_id: String,
	new_role: int,
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot modify squad roles during an active match."}
	if repo == null:
		return {"ok": false, "error": "Repository unavailable."}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null or listing.club_id != club_id:
		return {"ok": false, "error": "Player is not registered in this club's squad."}

	var clamped: int = clampi(new_role, TransferPlayerListing.SquadRole.KEY_PLAYER, TransferPlayerListing.SquadRole.YOUTH_PROSPECT)
	listing.squad_role = clamped
	if clamped != TransferPlayerListing.SquadRole.YOUTH_PROSPECT:
		listing.is_youth = false
	var c: ContractData = repo.get_active_contract(player_id)
	if c != null and c.club_id == club_id:
		c.squad_role = clamped
	if listing.player_data != null and not listing.is_career_pro:
		listing.player_data.squad_status = TransferPlayerListing.get_role_label(clamped)
	repo.mark_dirty()
	return {"ok": true, "player": listing, "role_label": TransferPlayerListing.get_role_label(clamped)}


static func promote_youth_player(
	repo: TransferMarketRepository,
	club_id: String,
	player_id: String,
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot promote youth players during an active match."}
	if repo == null:
		return {"ok": false, "error": "Repository unavailable."}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null or listing.club_id != club_id:
		return {"ok": false, "error": "Youth player not found in club squad."}
	if not listing.is_youth and listing.squad_role != TransferPlayerListing.SquadRole.YOUTH_PROSPECT:
		return {"ok": false, "error": "%s is already a senior squad member." % listing.get_name()}

	listing.is_youth = false
	listing.squad_role = TransferPlayerListing.SquadRole.ROTATION
	if listing.player_data != null and not listing.is_career_pro:
		listing.player_data.squad_status = TransferPlayerListing.get_role_label(listing.squad_role)
	var c: ContractData = repo.get_active_contract(player_id)
	if c != null and c.club_id == club_id:
		c.squad_role = listing.squad_role
	repo.mark_dirty()
	return {"ok": true, "player": listing, "message": "%s promoted to First Team (Rotation)." % listing.get_name()}


static func set_transfer_listed(
	repo: TransferMarketRepository,
	club_id: String,
	player_id: String,
	listed: bool,
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot update transfer list during an active match."}
	if repo == null:
		return {"ok": false, "error": "Repository unavailable."}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null or listing.club_id != club_id:
		return {"ok": false, "error": "Player not found in club squad."}

	listing.transfer_listed = listed
	listing.availability = TransferPlayerListing.Availability.LISTED if listed else TransferPlayerListing.Availability.AVAILABLE
	repo.mark_dirty()
	return {
		"ok": true,
		"player": listing,
		"message": "%s %s transfer list." % [listing.get_name(), "added to" if listed else "removed from"]
	}


static func register_new_signing(
	repo: TransferMarketRepository,
	club_id: String,
	listing: TransferPlayerListing,
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot register players during an active match."}
	if repo == null or listing == null:
		return {"ok": false, "error": "Invalid repository or player listing."}
	if not repo.has_club(club_id):
		return {"ok": false, "error": "Target club '%s' does not exist." % club_id}

	var val: Dictionary = listing.validate()
	if not bool(val.get("ok", false)):
		return val

	# Duplicate registration / two-club ownership guard
	if repo.players_by_id.has(listing.player_id):
		var existing: TransferPlayerListing = repo.players_by_id[listing.player_id] as TransferPlayerListing
		if existing.club_id == club_id:
			return {"ok": false, "error": "Player '%s' is already registered at club '%s'." % [listing.player_id, club_id]}
		if not existing.club_id.is_empty():
			return {"ok": false, "error": "Player '%s' already belongs to club '%s'; cannot belong to two clubs simultaneously." % [listing.player_id, existing.club_id]}

	listing.club_id = club_id
	if listing.player_data != null:
		listing.player_data.current_club_id = club_id
	repo.players_by_id[listing.player_id] = listing
	repo.mark_dirty()
	return {"ok": true, "player": listing}


static func remove_transferred_player(
	repo: TransferMarketRepository,
	club_id: String,
	player_id: String,
	destination_club_id: String = "",
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot remove players from active roster during a match."}
	if repo == null:
		return {"ok": false, "error": "Repository unavailable."}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null or listing.club_id != club_id:
		return {"ok": false, "error": "Player '%s' is not registered at club '%s'." % [player_id, club_id]}
	if not destination_club_id.is_empty() and not repo.has_club(destination_club_id):
		return {"ok": false, "error": "Destination club '%s' does not exist." % destination_club_id}

	# Enforce operational squad floor (>= 12 available players, >= 1 available GK) before any mutation
	var integrity_check: Dictionary = validate_selling_club_after_departure(repo, club_id, player_id)
	if not bool(integrity_check.get("ok", false)):
		return integrity_check

	listing.club_id = destination_club_id
	if listing.player_data != null:
		listing.player_data.current_club_id = destination_club_id
	if destination_club_id.is_empty():
		var c: ContractData = repo.get_active_contract(player_id)
		if c != null and c.club_id == club_id:
			c.status = ContractData.ContractStatus.TERMINATED
	repo.mark_dirty()
	return {"ok": true, "player": listing}
