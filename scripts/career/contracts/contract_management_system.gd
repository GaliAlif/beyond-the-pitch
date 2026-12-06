class_name ContractManagementSystem
extends RefCounted

## Phase 12 Contract Management System.
## Manages contract creation, single-active-contract enforcement, renewal proposals
## (wage, duration, squad role, release clause, signing bonus), wage bill validation,
## expiration tracking (ACTIVE -> EXPIRING -> EXPIRED), and expiring-contract alerts.
## Pure, deterministic, autoload-free.

const EXPIRING_ALERT_WEEKS: int = 12


static func get_club_contracts(
	repo: TransferMarketRepository,
	club_id: String,
	only_expiring: bool = false
) -> Array[ContractData]:
	var out: Array[ContractData] = []
	if repo == null:
		return out
	for pid in repo.active_contract_by_player.keys():
		var cid: String = str(repo.active_contract_by_player[pid])
		var c: ContractData = repo.contracts_by_id.get(cid, null) as ContractData
		if c == null or c.club_id != club_id:
			continue
		if c.status == ContractData.ContractStatus.TERMINATED:
			continue
		if only_expiring and c.status != ContractData.ContractStatus.EXPIRING and c.status != ContractData.ContractStatus.EXPIRED:
			continue
		out.append(c)
	out.sort_custom(func(a: ContractData, b: ContractData) -> bool:
		if a.get_expiration_abs_week() != b.get_expiration_abs_week():
			return a.get_expiration_abs_week() < b.get_expiration_abs_week()
		return a.contract_id < b.contract_id
	)
	return out


static func create_contract(
	repo: TransferMarketRepository,
	player_id: String,
	club_id: String,
	weekly_wage: int,
	duration_seasons: int,
	squad_role: int,
	release_clause: int,
	signing_bonus: int,
	current_season: int,
	current_week: int,
	replace_existing: bool = false
) -> Dictionary:
	if repo == null or not repo.is_initialized:
		return {"ok": false, "error": "Repository is not initialized."}
	if not repo.has_club(club_id):
		return {"ok": false, "error": "Club '%s' does not exist." % club_id}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null:
		return {"ok": false, "error": "Player '%s' not found." % player_id}

	# Duplicate active contract guard
	var existing: ContractData = repo.get_active_contract(player_id)
	if existing != null and existing.is_active_commitment() and not replace_existing:
		return {"ok": false, "error": "Player '%s' already has an active contract (%s)." % [player_id, existing.contract_id]}

	var c := ContractData.new()
	c.contract_id = repo.allocate_contract_id()
	c.player_id = player_id
	c.club_id = club_id
	c.start_season = maxi(1, current_season)
	c.start_week = clampi(current_week, 1, ContractData.WEEKS_PER_SEASON)
	c.duration_seasons = duration_seasons
	var exp_date: Vector2i = ContractData.add_seasons_to_date(c.start_season, c.start_week, maxi(1, duration_seasons))
	c.expiration_season = exp_date.x
	c.expiration_week = exp_date.y
	c.weekly_wage = weekly_wage
	c.squad_role = clampi(squad_role, TransferPlayerListing.SquadRole.KEY_PLAYER, TransferPlayerListing.SquadRole.YOUTH_PROSPECT)
	c.release_clause = release_clause
	c.signing_bonus = signing_bonus
	c.status = ContractData.ContractStatus.ACTIVE

	var val: Dictionary = c.validate()
	if not bool(val.get("ok", false)):
		return val

	# Terminate superseded contract cleanly when replacing
	if existing != null and existing.is_active_commitment():
		existing.status = ContractData.ContractStatus.TERMINATED
		repo.contract_history.append({
			"event": "TERMINATED",
			"contract_id": existing.contract_id,
			"player_id": player_id,
			"club_id": existing.club_id,
			"weekly_wage": existing.weekly_wage,
			"date": "S%d W%d" % [current_season, current_week]
		})

	repo.contracts_by_id[c.contract_id] = c
	repo.active_contract_by_player[player_id] = c.contract_id
	listing.squad_role = c.squad_role
	if listing.player_data != null and not listing.is_career_pro:
		listing.player_data.squad_status = TransferPlayerListing.get_role_label(c.squad_role)

	repo.contract_history.append({
		"event": "SIGNED",
		"contract_id": c.contract_id,
		"player_id": player_id,
		"player_name": listing.get_name(),
		"club_id": club_id,
		"weekly_wage": c.weekly_wage,
		"duration_seasons": c.duration_seasons,
		"squad_role": TransferPlayerListing.get_role_name(c.squad_role),
		"release_clause": c.release_clause,
		"signing_bonus": c.signing_bonus,
		"date": "S%d W%d" % [current_season, current_week]
	})
	repo.mark_dirty()
	return {"ok": true, "contract": c}


static func evaluate_renewal_proposal(
	repo: TransferMarketRepository,
	player_id: String,
	proposed_wage: int,
	proposed_duration: int,
	proposed_role: int,
	proposed_release_clause: int,
	signing_bonus: int = 0
) -> Dictionary:
	if repo == null:
		return {"accepted": false, "reason": "Repository unavailable.", "min_acceptable_wage": 0}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null or listing.player_data == null:
		return {"accepted": false, "reason": "Player not found.", "min_acceptable_wage": 0}
	if proposed_wage <= 0:
		return {"accepted": false, "reason": "Weekly wage must be positive.", "min_acceptable_wage": 100}
	if proposed_duration < 1 or proposed_duration > 5:
		return {"accepted": false, "reason": "Duration must be 1–5 seasons.", "min_acceptable_wage": 100}
	if proposed_release_clause < 0 or signing_bonus < 0:
		return {"accepted": false, "reason": "Release clause and signing bonus cannot be negative.", "min_acceptable_wage": 100}

	var cur: ContractData = repo.get_active_contract(player_id)
	var fair_wage: int = TransferPlayerListing.compute_fair_weekly_wage(listing.player_data, proposed_role)
	var current_wage: int = cur.weekly_wage if cur != null else fair_wage
	var expected_wage: float = maxf(float(fair_wage), float(current_wage) * 0.96)

	# Role satisfaction adjustment (higher role lowers wage demand slightly, demotion raises demand)
	var role_diff: int = proposed_role - listing.squad_role
	if role_diff > 0:
		# Demoted role -> demands higher compensation
		expected_wage *= (1.0 + float(role_diff) * 0.08)
	elif role_diff < 0:
		# Promoted role -> slightly more flexible
		expected_wage *= maxf(0.88, 1.0 + float(role_diff) * 0.04)

	# Long duration for young high-potential player asks for slight security premium
	if proposed_duration >= 4 and listing.get_age() <= 22 and listing.get_potential() >= listing.get_overall() + 10:
		expected_wage *= 1.07

	# Restrictive high release clause raises player wage expectation slightly
	if proposed_release_clause > 0 and proposed_release_clause > int(float(listing.market_value) * 2.2):
		expected_wage *= 1.06

	# Signing bonus offsets modest weekly wage gap
	var bonus_weekly_equiv: float = float(signing_bonus) / float(maxi(1, proposed_duration * ContractData.WEEKS_PER_SEASON))
	var effective_offer: float = float(proposed_wage) + bonus_weekly_equiv
	var min_acceptable: int = int(ceil(expected_wage * 0.94 / 10.0)) * 10

	if effective_offer < float(min_acceptable):
		return {
			"accepted": false,
			"reason": "%s declined renewal: expects at least $%d/wk for %s role." % [
				listing.get_name(), min_acceptable, TransferPlayerListing.get_role_label(proposed_role)
			],
			"min_acceptable_wage": min_acceptable
		}

	return {
		"accepted": true,
		"reason": "%s accepted the new %d-season contract ($%d/wk)." % [listing.get_name(), proposed_duration, proposed_wage],
		"min_acceptable_wage": min_acceptable
	}


static func renew_contract(
	repo: TransferMarketRepository,
	player_id: String,
	club_id: String,
	proposed_wage: int,
	proposed_duration: int,
	proposed_role: int,
	proposed_release_clause: int,
	signing_bonus: int,
	current_season: int,
	current_week: int
) -> Dictionary:
	if repo == null or not repo.is_initialized:
		return {"ok": false, "error": "Repository unavailable."}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null:
		return {"ok": false, "error": "Player '%s' not found." % player_id}
	if listing.club_id != club_id:
		return {"ok": false, "error": "Cannot renew contract for a player belonging to another club."}

	var club: Dictionary = repo.get_club(club_id)
	if club.is_empty():
		return {"ok": false, "error": "Club '%s' not found." % club_id}

	# Financial & wage budget check before renewal
	if signing_bonus < 0 or proposed_wage <= 0 or proposed_release_clause < 0:
		return {"ok": false, "error": "Invalid negative or zero contract financial values."}

	var cur: ContractData = repo.get_active_contract(player_id)
	var cur_wage: int = cur.weekly_wage if (cur != null and cur.is_active_commitment()) else 0
	var current_bill: int = repo.compute_club_weekly_wage_bill(club_id)
	var projected_bill: int = current_bill - cur_wage + proposed_wage
	var wage_budget: int = int(club.get("wage_budget", 0))
	if projected_bill > wage_budget:
		return {
			"ok": false,
			"error": "Exceeds club wage budget ($%d/wk projected vs $%d/wk limit)." % [projected_bill, wage_budget]
		}
	var transfer_budget: int = int(club.get("transfer_budget", 0))
	if signing_bonus > transfer_budget:
		return {
			"ok": false,
			"error": "Insufficient transfer budget for $%d signing bonus (available: $%d)." % [signing_bonus, transfer_budget]
		}

	var eval: Dictionary = evaluate_renewal_proposal(
		repo, player_id, proposed_wage, proposed_duration, proposed_role, proposed_release_clause, signing_bonus
	)
	if not bool(eval.get("accepted", false)):
		return {
			"ok": false,
			"rejected_by_player": true,
			"error": str(eval.get("reason", "Player declined renewal.")),
			"min_acceptable_wage": int(eval.get("min_acceptable_wage", proposed_wage))
		}

	if signing_bonus > 0:
		club["transfer_budget"] = maxi(0, transfer_budget - signing_bonus)

	var created: Dictionary = create_contract(
		repo, player_id, club_id, proposed_wage, proposed_duration,
		proposed_role, proposed_release_clause, signing_bonus,
		current_season, current_week, true
	)
	if not bool(created.get("ok", false)):
		return created

	created["message"] = str(eval.get("reason", "Contract renewed."))
	return created


static func update_release_clause(
	repo: TransferMarketRepository,
	contract_id: String,
	new_release_clause: int
) -> Dictionary:
	if repo == null or not repo.contracts_by_id.has(contract_id):
		return {"ok": false, "error": "Contract not found."}
	if new_release_clause < 0:
		return {"ok": false, "error": "Release clause cannot be negative."}
	var c: ContractData = repo.contracts_by_id[contract_id] as ContractData
	if not c.is_active_commitment():
		return {"ok": false, "error": "Cannot modify release clause on an inactive contract."}
	c.release_clause = new_release_clause
	repo.mark_dirty()
	return {"ok": true, "contract": c}


static func refresh_contract_statuses(
	repo: TransferMarketRepository,
	current_season: int,
	current_week: int,
	notify_club_id: String = ""
) -> Array[Dictionary]:
	var alerts: Array[Dictionary] = []
	if repo == null or not repo.is_initialized:
		return alerts

	var changed: bool = false
	for pid in repo.active_contract_by_player.keys():
		var cid: String = str(repo.active_contract_by_player[pid])
		var c: ContractData = repo.contracts_by_id.get(cid, null) as ContractData
		if c == null or c.status == ContractData.ContractStatus.TERMINATED:
			continue

		var rem: int = c.get_remaining_weeks(current_season, current_week)
		var prev_status: int = c.status
		if rem <= 0:
			c.status = ContractData.ContractStatus.EXPIRED
		elif rem <= EXPIRING_ALERT_WEEKS:
			c.status = ContractData.ContractStatus.EXPIRING
		elif c.status == ContractData.ContractStatus.EXPIRING or c.status == ContractData.ContractStatus.EXPIRED:
			c.status = ContractData.ContractStatus.ACTIVE

		if c.status != prev_status:
			changed = true

		if (
			(c.status == ContractData.ContractStatus.EXPIRING or c.status == ContractData.ContractStatus.EXPIRED)
			and (notify_club_id.is_empty() or c.club_id == notify_club_id)
		):
			var listing: TransferPlayerListing = repo.get_player(String(pid))
			alerts.append({
				"contract_id": c.contract_id,
				"player_id": String(pid),
				"player_name": listing.get_name() if listing != null else String(pid),
				"club_id": c.club_id,
				"remaining_weeks": rem,
				"status": ContractData.get_status_name(c.status),
				"weekly_wage": c.weekly_wage,
				"expiration_label": c.get_expiration_date_label()
			})

	if changed:
		repo.mark_dirty()
	return alerts
