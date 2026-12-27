class_name SquadMatchBridge
extends RefCounted

## Phase 13.1 Squad-to-Match Bridge.
## Translates authoritative managed club squads (TransferMarketRepository + SquadManagementSystem)
## into validated TeamRoster instances compatible with Phases 1-11 FootballMatch & AI systems.
##
## Policy:
## - CAREER_FIXTURE: Managed squad is strictly authoritative. Invalid squads stop match
##   initialization cleanly with structured ERR_* codes and NEVER silently fall back.
## - EXHIBITION: Allows generic TeamRoster.build_for_club() fallback when managed squad data
##   is unavailable or invalid, explicitly setting used_fallback = true.
##
## Pure, deterministic, autoload-free. Never mutates canonical managed squad records.

enum MatchMode {
	CAREER_FIXTURE,
	EXHIBITION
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


## Validates whether a club's managed squad satisfies legal CAREER_FIXTURE requirements
## without constructing a TeamRoster or mutating any canonical state.
static func validate_managed_lineup(
	repo: TransferMarketRepository,
	club_id: String,
	formation_id: String,
	require_career_pro: bool = false,
	career_pro: PlayerData = null
) -> Dictionary:
	var error_codes: Array[String] = []
	var errors: Array[String] = []

	if repo == null or not repo.is_initialized:
		error_codes.append(ERR_REPO_UNINITIALIZED)
		errors.append("Career management repository is not initialized.")
		return _validation_dict(false, error_codes, errors, 0, 0)

	if club_id.is_empty() or not repo.has_club(club_id):
		error_codes.append(ERR_CLUB_NOT_FOUND)
		errors.append("Club '%s' is not registered in the career repository." % club_id)
		return _validation_dict(false, error_codes, errors, 0, 0)

	if not _is_valid_formation_id(formation_id):
		error_codes.append(ERR_INVALID_FORMATION)
		errors.append("Formation '%s' is invalid or unregistered." % formation_id)

	var integrity: Dictionary = SquadManagementSystem.evaluate_squad_integrity(repo, club_id)
	var avail_count: int = int(integrity.get("available_players", 0))
	var avail_gks: int = int(integrity.get("available_gks", 0))
	for code in (integrity.get("legal_error_codes", []) as Array):
		var c_str: String = String(code)
		if not error_codes.has(c_str):
			error_codes.append(c_str)
	for msg in (integrity.get("legal_errors", []) as Array):
		errors.append(String(msg))

	if require_career_pro:
		var pro_check: Dictionary = _validate_career_pro(repo, club_id, career_pro)
		if not bool(pro_check.get("ok", false)):
			error_codes.append(ERR_CAREER_PRO_INVALID)
			errors.append(str(pro_check.get("error", "Career Pro is missing or invalid.")))

	return _validation_dict(error_codes.is_empty(), error_codes, errors, avail_count, avail_gks)


## Builds a simulation TeamRoster from the managed squad (or generic fallback in EXHIBITION mode only).
## Optional explicit_starter_ids / explicit_sub_ids allow callers or tests to validate custom lineups;
## when empty, starters and substitutes are selected deterministically via SquadManagementSystem.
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
) -> Dictionary:
	var club_id: String = str(club.get("id", ""))
	var require_pro: bool = (career_pro != null and not club_id.is_empty() and career_pro.current_club_id == club_id)

	# Formation validity is mandatory in BOTH Career and Exhibition modes
	if not _is_valid_formation_id(p_formation_id):
		return _build_result(false, null, false, [ERR_INVALID_FORMATION], ["Formation '%s' is invalid or unregistered." % p_formation_id])

	var formation: FormationData = FormationData.get_formation(p_formation_id)
	if formation == null:
		return _build_result(false, null, false, [ERR_INVALID_FORMATION], ["Failed to load formation '%s'." % p_formation_id])

	# Attempt authoritative managed build first
	var managed_attempt: Dictionary = _build_from_managed_repo(
		p_team_id, club, club_id, formation, p_attack_direction,
		repo, career_pro, require_pro, max_subs, explicit_starter_ids, explicit_sub_ids
	)
	if bool(managed_attempt.get("ok", false)):
		return managed_attempt

	# Strict CAREER_FIXTURE policy: NEVER silently fall back to generic players!
	if mode == MatchMode.CAREER_FIXTURE:
		return managed_attempt

	# EXHIBITION mode only: permitted to fall back to TeamRoster.build_for_club()
	var fallback_roster: TeamRoster = TeamRoster.build_for_club(
		p_team_id, club, formation.id, p_attack_direction, career_pro, clampi(max_subs, 0, MAX_BENCH_SIZE)
	)
	var fb_val: Dictionary = fallback_roster.validate()
	if not bool(fb_val.get("ok", false)):
		var fb_codes: Array[String] = [ERR_ROSTER_VALIDATION_FAILED]
		var fb_errs: Array[String] = [str(fb_val.get("error", "Exhibition fallback roster validation failed."))]
		return _build_result(false, null, true, fb_codes, fb_errs)

	return _build_result(true, fallback_roster, true, [], [])


static func _build_from_managed_repo(
	p_team_id: int,
	club: Dictionary,
	club_id: String,
	formation: FormationData,
	p_attack_direction: int,
	repo: TransferMarketRepository,
	career_pro: PlayerData,
	require_pro: bool,
	max_subs: int,
	explicit_starter_ids: Array[String],
	explicit_sub_ids: Array[String]
) -> Dictionary:
	var error_codes: Array[String] = []
	var errors: Array[String] = []

	if repo == null or not repo.is_initialized:
		return _build_result(false, null, false, [ERR_REPO_UNINITIALIZED], ["Career management repository is not initialized."])

	if club_id.is_empty() or not repo.has_club(club_id):
		return _build_result(false, null, false, [ERR_CLUB_NOT_FOUND], ["Club '%s' not found in career repository." % club_id])

	if require_pro:
		var pro_check: Dictionary = _validate_career_pro(repo, club_id, career_pro)
		if not bool(pro_check.get("ok", false)):
			error_codes.append(ERR_CAREER_PRO_INVALID)
			errors.append(str(pro_check.get("error", "Invalid Career Pro registration.")))

	# Resolve starter and substitute listings
	var starter_listings: Array[TransferPlayerListing] = []
	var sub_listings: Array[TransferPlayerListing] = []
	var seen_ids: Dictionary = {}

	if not explicit_starter_ids.is_empty() or not explicit_sub_ids.is_empty():
		# Explicit selection validation path
		for pid in explicit_starter_ids:
			var l_check: Dictionary = _resolve_and_check_listing(repo, club_id, pid, seen_ids, "Starter")
			if not bool(l_check.get("ok", false)):
				_append_unique(error_codes, str(l_check["code"]))
				errors.append(str(l_check["error"]))
			else:
				starter_listings.append(l_check["listing"] as TransferPlayerListing)

		var sub_limit: int = clampi(max_subs, 0, MAX_BENCH_SIZE)
		for pid in explicit_sub_ids:
			var s_check: Dictionary = _resolve_and_check_listing(repo, club_id, pid, seen_ids, "Substitute")
			if not bool(s_check.get("ok", false)):
				_append_unique(error_codes, str(s_check["code"]))
				errors.append(str(s_check["error"]))
			elif sub_listings.size() < sub_limit:
				sub_listings.append(s_check["listing"] as TransferPlayerListing)
	else:
		# Deterministic managed selection from repository via SquadManagementSystem
		var available_club_players: Array[TransferPlayerListing] = []
		var club_seen: Dictionary = {}
		for listing in repo.get_club_players(club_id):
			if listing == null or listing.player_id.is_empty():
				continue
			if club_seen.has(listing.player_id):
				continue
			club_seen[listing.player_id] = true
			if listing.club_id != club_id:
				continue
			if listing.player_data == null or not bool(listing.validate().get("ok", false)):
				continue
			if not listing.is_available or listing.availability == TransferPlayerListing.Availability.UNAVAILABLE:
				continue
			available_club_players.append(listing)

		var lineup: Dictionary = SquadManagementSystem.compute_starting_xi_and_subs(available_club_players)
		for s_item in (lineup.get("starters", []) as Array):
			var sl: TransferPlayerListing = s_item as TransferPlayerListing
			if sl != null:
				if seen_ids.has(sl.player_id):
					_append_unique(error_codes, ERR_DUPLICATE_PLAYER_ID)
					errors.append("Duplicate starter player_id '%s'." % sl.player_id)
				else:
					seen_ids[sl.player_id] = true
					starter_listings.append(sl)

		var sub_limit: int = clampi(max_subs, 0, MAX_BENCH_SIZE)
		for b_item in (lineup.get("substitutes", []) as Array):
			var bl: TransferPlayerListing = b_item as TransferPlayerListing
			if bl != null and sub_listings.size() < sub_limit:
				if seen_ids.has(bl.player_id):
					_append_unique(error_codes, ERR_DUPLICATE_PLAYER_ID)
					errors.append("Duplicate substitute player_id '%s'." % bl.player_id)
				else:
					seen_ids[bl.player_id] = true
					sub_listings.append(bl)

	# Enforce exact starter count (11)
	if starter_listings.size() != TeamRoster.STARTER_COUNT:
		_append_unique(error_codes, ERR_INSUFFICIENT_PLAYERS)
		errors.append("Club '%s' requires exactly %d available starters (found %d)." % [
			club_id, TeamRoster.STARTER_COUNT, starter_listings.size()
		])

	# Enforce exactly 1 goalkeeper in starting XI
	var gk_starters: Array[TransferPlayerListing] = []
	for sl in starter_listings:
		if sl.get_position() == "GK":
			gk_starters.append(sl)
	if gk_starters.is_empty():
		_append_unique(error_codes, ERR_NO_GOALKEEPER)
		errors.append("Club '%s' starting XI has no available goalkeeper." % club_id)
	elif gk_starters.size() > 1:
		_append_unique(error_codes, ERR_ROSTER_VALIDATION_FAILED)
		errors.append("Club '%s' starting XI has %d goalkeepers (exactly 1 required)." % [club_id, gk_starters.size()])

	# Verify Career Pro presence in roster when required
	if require_pro:
		var pro_in_roster: bool = false
		for sl in starter_listings:
			if sl.is_career_pro and sl.player_data == career_pro:
				pro_in_roster = true
				break
		if not pro_in_roster:
			for bl in sub_listings:
				if bl.is_career_pro and bl.player_data == career_pro:
					pro_in_roster = true
					break
		if not pro_in_roster:
			_append_unique(error_codes, ERR_CAREER_PRO_INVALID)
			errors.append("Career Pro is missing or has a mismatched canonical PlayerData reference.")

	if not error_codes.is_empty():
		return _build_result(false, null, false, error_codes, errors)

	# Build simulation TeamRoster cleanly without mutating any TransferPlayerListing or PlayerData
	var roster := TeamRoster.new()
	roster.team_id = p_team_id
	roster.club_id = club_id
	roster.club_name = str(club.get("name", repo.get_club(club_id).get("name", "Club")))
	roster.short_name = str(club.get("short_name", repo.get_club(club_id).get("short_name", "CLB")))
	roster.formation_id = formation.id
	roster.attack_direction = 1 if p_attack_direction >= 0 else -1
	roster.primary_color = Color.from_string(str(club.get("primary_color", "#D62828")), Color(0.84, 0.16, 0.16))
	roster.secondary_color = Color.from_string(str(club.get("secondary_color", "#F8F9FA")), Color.WHITE)

	var slot_assignments: Dictionary = _assign_starters_to_formation_slots(starter_listings, formation)
	var used_shirts: Dictionary = {}

	for slot_idx in range(formation.slots.size()):
		var slot: Dictionary = formation.slots[slot_idx]
		var listing: TransferPlayerListing = slot_assignments.get(slot_idx, null) as TransferPlayerListing
		if listing == null:
			return _build_result(false, null, false, [ERR_ROSTER_VALIDATION_FAILED], ["Failed to map formation slot %d." % slot_idx])

		var entry := TeamRoster.RosterEntry.new()
		entry.player_id = listing.player_id
		entry.team_id = p_team_id
		entry.shirt_number = _allocate_unique_shirt(listing.shirt_number, used_shirts)
		entry.display_name = listing.get_name()
		entry.position = listing.get_position()
		entry.role = str(slot.get("role", listing.get_position()))
		entry.formation_slot = slot_idx
		entry.is_starter = true
		entry.is_substitute = false
		entry.is_goalkeeper = bool(slot.get("is_goalkeeper", false))
		entry.is_career_pro = listing.is_career_pro
		# Preserve canonical PlayerData reference directly (never clone!)
		entry.player_data = career_pro if (listing.is_career_pro and career_pro != null) else listing.player_data
		roster.starters.append(entry)

	for sub_l in sub_listings:
		var sub := TeamRoster.RosterEntry.new()
		sub.player_id = sub_l.player_id
		sub.team_id = p_team_id
		sub.shirt_number = _allocate_unique_shirt(sub_l.shirt_number, used_shirts)
		sub.display_name = sub_l.get_name()
		sub.position = sub_l.get_position()
		sub.role = "SUB"
		sub.formation_slot = -1
		sub.is_starter = false
		sub.is_substitute = true
		sub.is_goalkeeper = (sub_l.get_position() == "GK")
		sub.is_career_pro = sub_l.is_career_pro
		sub.player_data = career_pro if (sub_l.is_career_pro and career_pro != null) else sub_l.player_data
		roster.substitutes.append(sub)

	var val: Dictionary = roster.validate()
	if not bool(val.get("ok", false)):
		return _build_result(false, null, false, [ERR_ROSTER_VALIDATION_FAILED], [str(val.get("error", "TeamRoster validation failed."))])

	return _build_result(true, roster, false, [], [])


static func _assign_starters_to_formation_slots(
	starters: Array[TransferPlayerListing],
	formation: FormationData
) -> Dictionary:
	var assigned: Dictionary = {} # slot_idx -> TransferPlayerListing
	var remaining: Array[TransferPlayerListing] = starters.duplicate()

	# 1. Assign GK strictly to GK slot
	var gk_slot_idx: int = -1
	for i in range(formation.slots.size()):
		if bool(formation.slots[i].get("is_goalkeeper", false)):
			gk_slot_idx = i
			break
	if gk_slot_idx >= 0:
		for p in remaining:
			if p.get_position() == "GK":
				assigned[gk_slot_idx] = p
				remaining.erase(p)
				break

	# 2. Assign Career Pro to their best matching open slot
	for p in remaining:
		if p.is_career_pro:
			var best_idx: int = formation.find_best_slot_for_position(p.get_position())
			if best_idx >= 0 and not assigned.has(best_idx):
				assigned[best_idx] = p
				remaining.erase(p)
			break

	# 3. Exact position matches for open slots
	for i in range(formation.slots.size()):
		if assigned.has(i):
			continue
		var slot_pos: String = str(formation.slots[i].get("position", ""))
		var match_p: TransferPlayerListing = null
		for p in remaining:
			if p.get_position() == slot_pos:
				match_p = p
				break
		if match_p != null:
			assigned[i] = match_p
			remaining.erase(match_p)

	# 4. Tactical line group matches (DEF / MID / FWD)
	for i in range(formation.slots.size()):
		if assigned.has(i):
			continue
		var slot_line: String = str(formation.slots[i].get("line", ""))
		var match_p: TransferPlayerListing = null
		for p in remaining:
			if TransferPlayerListing.get_position_group(p.get_position()) == slot_line:
				match_p = p
				break
		if match_p != null:
			assigned[i] = match_p
			remaining.erase(match_p)

	# 5. Deterministic fill for any remaining open outfield slots
	for i in range(formation.slots.size()):
		if assigned.has(i) or remaining.is_empty():
			continue
		assigned[i] = remaining[0]
		remaining.remove_at(0)

	return assigned


static func _resolve_and_check_listing(
	repo: TransferMarketRepository,
	club_id: String,
	player_id: String,
	seen_ids: Dictionary,
	role_label: String
) -> Dictionary:
	if player_id.is_empty():
		return {"ok": false, "code": ERR_ROSTER_VALIDATION_FAILED, "error": "%s has empty player_id." % role_label}
	if seen_ids.has(player_id):
		return {"ok": false, "code": ERR_DUPLICATE_PLAYER_ID, "error": "Duplicate player_id '%s' in matchday selection." % player_id}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null:
		return {"ok": false, "code": ERR_ROSTER_VALIDATION_FAILED, "error": "%s player_id '%s' does not exist in repository." % [role_label, player_id]}
	if listing.club_id != club_id:
		return {"ok": false, "code": ERR_WRONG_CLUB_OWNERSHIP, "error": "%s '%s' belongs to club '%s', not '%s'." % [role_label, player_id, listing.club_id, club_id]}
	if listing.player_data == null or not bool(listing.validate().get("ok", false)):
		return {"ok": false, "code": ERR_ROSTER_VALIDATION_FAILED, "error": "%s '%s' has invalid canonical PlayerData." % [role_label, player_id]}
	if not listing.is_available or listing.availability == TransferPlayerListing.Availability.UNAVAILABLE:
		return {"ok": false, "code": ERR_INSUFFICIENT_PLAYERS, "error": "%s '%s' is currently unavailable." % [role_label, player_id]}
	seen_ids[player_id] = true
	return {"ok": true, "listing": listing}


static func _validate_career_pro(
	repo: TransferMarketRepository,
	club_id: String,
	career_pro: PlayerData
) -> Dictionary:
	if career_pro == null:
		return {"ok": false, "error": "Career Pro PlayerData reference is null."}
	var pro_listing: TransferPlayerListing = repo.get_player(TransferMarketRepository.CAREER_PRO_ID)
	if pro_listing == null:
		return {"ok": false, "error": "Career Pro listing '%s' is missing from repository." % TransferMarketRepository.CAREER_PRO_ID}
	if not pro_listing.is_career_pro:
		return {"ok": false, "error": "Career Pro listing flag is false."}
	if pro_listing.club_id != club_id or career_pro.current_club_id != club_id:
		return {"ok": false, "error": "Career Pro club ownership mismatch ('%s' vs '%s')." % [pro_listing.club_id, club_id]}
	if pro_listing.player_data != career_pro:
		return {"ok": false, "error": "Career Pro listing does not reference the canonical PlayerData instance."}
	if not pro_listing.is_available or pro_listing.availability == TransferPlayerListing.Availability.UNAVAILABLE:
		return {"ok": false, "error": "Career Pro is marked unavailable."}
	return {"ok": true, "error": ""}


static func _is_valid_formation_id(formation_id: String) -> bool:
	if formation_id.strip_edges().is_empty():
		return false
	return FormationData.get_formation_ids().has(formation_id)


static func _allocate_unique_shirt(preferred: int, used_shirts: Dictionary) -> int:
	var num: int = clampi(preferred, 1, 99)
	while used_shirts.has(num) and num < 99:
		num += 1
	while used_shirts.has(num) and num > 1:
		num -= 1
	used_shirts[num] = true
	return num


static func _append_unique(arr: Array[String], val: String) -> void:
	if not val.is_empty() and not arr.has(val):
		arr.append(val)


static func _validation_dict(
	ok: bool,
	error_codes: Array[String],
	errors: Array[String],
	available_players: int,
	available_gks: int
) -> Dictionary:
	return {
		"ok": ok,
		"error_codes": error_codes,
		"errors": errors,
		"available_players": available_players,
		"available_gks": available_gks
	}


static func _build_result(
	ok: bool,
	roster: TeamRoster,
	used_fallback: bool,
	error_codes: Array[String],
	errors: Array[String]
) -> Dictionary:
	return {
		"ok": ok,
		"roster": roster,
		"used_fallback": used_fallback,
		"error_codes": error_codes,
		"errors": errors
	}
