class_name TransferNegotiationSystem
extends RefCounted

## Phase 12 Multi-Stage Permanent Transfer Negotiation System.
## Workflow:
##   1. Submit transfer offer -> deterministic selling club evaluation (ACCEPTED / COUNTER_OFFER / REJECTED)
##   2. User can submit revised offer, accept club counter-offer, or withdraw
##   3. Once club accepts -> propose player personal contract (deterministic player evaluation)
##   4. Complete permanent transfer atomically & idempotently (transaction_id guarded),
##      updating buying/selling club finances, terminating old contract, signing new contract,
##      and registering player into buying club squad.
## Pure, deterministic, autoload-free.

const MAX_NEGOTIATION_ROUNDS: int = 4


## Computes the selling club's deterministic valuation threshold (asking price) based on:
## market value, remaining contract duration, age, OVR, potential, club finances, and squad importance.
static func compute_club_asking_price(
	repo: TransferMarketRepository,
	listing: TransferPlayerListing,
	current_season: int,
	current_week: int
) -> int:
	if repo == null or listing == null:
		return 1000
	var base_val: float = float(maxi(500, listing.market_value))
	var contract: ContractData = repo.get_active_contract(listing.player_id)
	var rem_weeks: int = contract.get_remaining_weeks(current_season, current_week) if contract != null else 20
	var selling_club: Dictionary = repo.get_club(listing.club_id)
	var fin_health: float = clampf(float(selling_club.get("financial_health", 0.6)), 0.3, 1.0)

	# Contract duration factor: expiring contracts sell at a discount; multi-year contracts command a premium
	var contract_mult: float = 1.0
	if rem_weeks <= 6:
		contract_mult = 0.72
	elif rem_weeks <= 12:
		contract_mult = 0.86
	elif rem_weeks >= 40:
		contract_mult = 1.12

	# Squad importance factor
	var role_mult: float = 1.0
	match listing.squad_role:
		TransferPlayerListing.SquadRole.KEY_PLAYER: role_mult = 1.24
		TransferPlayerListing.SquadRole.IMPORTANT_PLAYER: role_mult = 1.14
		TransferPlayerListing.SquadRole.REGULAR_STARTER: role_mult = 1.05
		TransferPlayerListing.SquadRole.ROTATION: role_mult = 0.98
		TransferPlayerListing.SquadRole.BACKUP: role_mult = 0.90
		TransferPlayerListing.SquadRole.YOUTH_PROSPECT: role_mult = 1.04

	# Transfer-listed discount
	var listed_mult: float = 0.85 if listing.transfer_listed else 1.0

	# Selling club financial pressure (cash-strapped clubs sell slightly closer to value)
	var fin_mult: float = lerpf(0.92, 1.10, (fin_health - 0.3) / 0.7)

	# Young high-potential upside premium
	var age: int = listing.get_age()
	var upside: int = maxi(0, listing.get_potential() - listing.get_overall())
	var pot_mult: float = 1.0 + (float(upside) * 0.006 if age <= 22 else 0.0)

	var asking: float = base_val * contract_mult * role_mult * listed_mult * fin_mult * pot_mult

	# Release clause caps asking price if active and lower
	if contract != null and contract.release_clause > 0:
		asking = minf(asking, float(contract.release_clause))

	return maxi(500, int(round(asking / 50.0)) * 50)


static func submit_offer(
	repo: TransferMarketRepository,
	buying_club_id: String,
	player_id: String,
	initial_fee: int,
	current_season: int,
	current_week: int,
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot initiate transfers during an active match."}
	if repo == null or not repo.is_initialized:
		return {"ok": false, "error": "Transfer repository is not initialized."}
	if initial_fee <= 0:
		return {"ok": false, "error": "Transfer offer fee must be positive."}
	if not repo.has_club(buying_club_id):
		return {"ok": false, "error": "Buying club '%s' not found." % buying_club_id}

	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null:
		return {"ok": false, "error": "Target player '%s' not found." % player_id}
	if listing.club_id == buying_club_id:
		return {"ok": false, "error": "Player already belongs to your club."}
	if listing.availability == TransferPlayerListing.Availability.NOT_FOR_SALE or listing.availability == TransferPlayerListing.Availability.UNAVAILABLE:
		return {"ok": false, "error": "%s is currently marked Not For Sale." % listing.get_name()}

	# Enforce selling-club operational minimum squad (>= 12 available players, >= 1 GK after sale)
	var seller_guard: Dictionary = SquadManagementSystem.validate_selling_club_after_departure(repo, listing.club_id, player_id)
	if not bool(seller_guard.get("ok", false)):
		return seller_guard

	var buyer: Dictionary = repo.get_club(buying_club_id)
	var budget: int = int(buyer.get("transfer_budget", 0))
	if initial_fee > budget:
		return {"ok": false, "error": "Insufficient transfer budget ($%d offered vs $%d available)." % [initial_fee, budget]}

	# Prevent duplicate open offer for the same player by the same club
	for oid in repo.offers_by_id.keys():
		var existing: TransferOfferData = repo.offers_by_id[oid] as TransferOfferData
		if existing != null and existing.buying_club_id == buying_club_id and existing.player_id == player_id and existing.is_open():
			return {"ok": false, "error": "An active negotiation (%s) already exists for %s." % [existing.transfer_id, listing.get_name()]}

	var offer := TransferOfferData.new()
	offer.transfer_id = repo.allocate_offer_id()
	offer.buying_club_id = buying_club_id
	offer.selling_club_id = listing.club_id
	offer.player_id = player_id
	offer.initial_offer = initial_fee
	offer.negotiated_fee = initial_fee
	offer.created_season = current_season
	offer.created_week = current_week
	offer.round_count = 1
	offer.status = TransferOfferData.OfferStatus.PENDING
	offer.add_history_entry("BUYER", "SUBMIT_OFFER", initial_fee, "Initial transfer bid submitted.", current_season, current_week)

	repo.offers_by_id[offer.transfer_id] = offer
	var eval: Dictionary = _evaluate_club_response(repo, offer, listing, current_season, current_week)
	repo.mark_dirty()
	return {
		"ok": true,
		"offer": offer,
		"decision": str(eval.get("decision", "PENDING")),
		"reason": offer.last_response_reason,
		"asking_price": int(eval.get("asking_price", 0))
	}


static func submit_revised_offer(
	repo: TransferMarketRepository,
	transfer_id: String,
	revised_fee: int,
	current_season: int,
	current_week: int,
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot negotiate transfers during an active match."}
	if repo == null or not repo.offers_by_id.has(transfer_id):
		return {"ok": false, "error": "Transfer offer '%s' not found." % transfer_id}
	if revised_fee <= 0:
		return {"ok": false, "error": "Revised offer fee must be positive."}

	var offer: TransferOfferData = repo.offers_by_id[transfer_id] as TransferOfferData
	if offer.status != TransferOfferData.OfferStatus.COUNTER_OFFER and offer.status != TransferOfferData.OfferStatus.PENDING:
		return {"ok": false, "error": "Offer is %s and cannot be renegotiated." % TransferOfferData.get_status_name(offer.status)}

	var buyer: Dictionary = repo.get_club(offer.buying_club_id)
	var budget: int = int(buyer.get("transfer_budget", 0))
	if revised_fee > budget:
		return {"ok": false, "error": "Insufficient transfer budget ($%d offered vs $%d available)." % [revised_fee, budget]}

	var listing: TransferPlayerListing = repo.get_player(offer.player_id)
	if listing == null or listing.club_id != offer.selling_club_id:
		offer.status = TransferOfferData.OfferStatus.WITHDRAWN
		repo.mark_dirty()
		return {"ok": false, "error": "Target player is no longer registered at the selling club."}

	offer.round_count += 1
	offer.negotiated_fee = revised_fee
	offer.add_history_entry("BUYER", "REVISED_OFFER", revised_fee, "Submitted improved offer.", current_season, current_week)

	var eval: Dictionary = _evaluate_club_response(repo, offer, listing, current_season, current_week)
	repo.mark_dirty()
	return {
		"ok": true,
		"offer": offer,
		"decision": str(eval.get("decision", "PENDING")),
		"reason": offer.last_response_reason,
		"asking_price": int(eval.get("asking_price", 0))
	}


static func accept_counter_offer(
	repo: TransferMarketRepository,
	transfer_id: String,
	current_season: int,
	current_week: int,
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot accept transfer offers during an active match."}
	if repo == null or not repo.offers_by_id.has(transfer_id):
		return {"ok": false, "error": "Transfer offer not found."}
	var offer: TransferOfferData = repo.offers_by_id[transfer_id] as TransferOfferData
	if offer.status != TransferOfferData.OfferStatus.COUNTER_OFFER or offer.counter_fee <= 0:
		return {"ok": false, "error": "No active counter-offer to accept."}

	var buyer: Dictionary = repo.get_club(offer.buying_club_id)
	var budget: int = int(buyer.get("transfer_budget", 0))
	if offer.counter_fee > budget:
		return {"ok": false, "error": "Cannot afford counter-offer of $%d (budget: $%d)." % [offer.counter_fee, budget]}

	offer.negotiated_fee = offer.counter_fee
	offer.status = TransferOfferData.OfferStatus.ACCEPTED
	offer.last_response_reason = "Fee of $%d agreed with selling club. Ready for player contract talks." % offer.negotiated_fee
	offer.add_history_entry("BUYER", "ACCEPT_COUNTER", offer.negotiated_fee, offer.last_response_reason, current_season, current_week)
	repo.mark_dirty()
	return {"ok": true, "offer": offer, "reason": offer.last_response_reason}


static func withdraw_offer(
	repo: TransferMarketRepository,
	transfer_id: String,
	current_season: int,
	current_week: int
) -> Dictionary:
	if repo == null or not repo.offers_by_id.has(transfer_id):
		return {"ok": false, "error": "Transfer offer not found."}
	var offer: TransferOfferData = repo.offers_by_id[transfer_id] as TransferOfferData
	if offer.status == TransferOfferData.OfferStatus.COMPLETED:
		return {"ok": false, "error": "Cannot withdraw an already completed transfer."}
	if offer.status == TransferOfferData.OfferStatus.WITHDRAWN:
		return {"ok": true, "offer": offer, "reason": "Offer already withdrawn."}

	offer.status = TransferOfferData.OfferStatus.WITHDRAWN
	offer.last_response_reason = "Transfer offer withdrawn by buying club."
	offer.add_history_entry("BUYER", "WITHDRAW", offer.negotiated_fee, offer.last_response_reason, current_season, current_week)
	repo.mark_dirty()
	return {"ok": true, "offer": offer, "reason": offer.last_response_reason}


static func _evaluate_club_response(
	repo: TransferMarketRepository,
	offer: TransferOfferData,
	listing: TransferPlayerListing,
	current_season: int,
	current_week: int
) -> Dictionary:
	var asking: int = compute_club_asking_price(repo, listing, current_season, current_week)
	var offered: int = offer.negotiated_fee
	var ratio: float = float(offered) / float(maxi(1, asking))

	# Instant acceptance if meeting release clause or >= 96% of asking price
	var contract: ContractData = repo.get_active_contract(listing.player_id)
	var meets_clause: bool = (contract != null and contract.release_clause > 0 and offered >= contract.release_clause)

	if meets_clause or ratio >= 0.96:
		offer.status = TransferOfferData.OfferStatus.ACCEPTED
		offer.counter_fee = offered
		offer.last_response_reason = (
			"Release clause triggered! Club accepted $%d. Proceed to player contract negotiation." % offered
			if meets_clause else
			"Selling club accepted $%d. Proceed to player contract negotiation." % offered
		)
		offer.add_history_entry("SELLER", "ACCEPTED", offered, offer.last_response_reason, current_season, current_week)
		return {"decision": "ACCEPTED", "asking_price": asking}

	# Insultingly low bid (< 62% of asking) or too many rounds -> outright rejection
	if ratio < 0.62 or offer.round_count >= MAX_NEGOTIATION_ROUNDS:
		offer.status = TransferOfferData.OfferStatus.REJECTED
		offer.last_response_reason = (
			"Negotiations broke down after %d rounds without agreement (valuation ~$%d)." % [offer.round_count, asking]
			if offer.round_count >= MAX_NEGOTIATION_ROUNDS else
			"Selling club rejected $%d as far below valuation (~$%d)." % [offered, asking]
		)
		offer.add_history_entry("SELLER", "REJECTED", offered, offer.last_response_reason, current_season, current_week)
		return {"decision": "REJECTED", "asking_price": asking}

	# Reasonable opening/revised bid (62%..95%) -> deterministic counter-offer tapering slightly across rounds
	var concession: float = clampf(1.0 - float(offer.round_count - 1) * 0.035, 0.91, 1.0)
	var target_counter: int = maxi(offered + 50, int(round((float(asking) * concession) / 50.0)) * 50)
	offer.status = TransferOfferData.OfferStatus.COUNTER_OFFER
	offer.counter_fee = target_counter
	offer.last_response_reason = "Selling club countered with $%d (original ask ~$%d)." % [target_counter, asking]
	offer.add_history_entry("SELLER", "COUNTER_OFFER", target_counter, offer.last_response_reason, current_season, current_week)
	return {"decision": "COUNTER_OFFER", "asking_price": asking}


## Stage 2: Player evaluates personal contract terms after selling club accepts fee.
static func evaluate_player_contract_offer(
	repo: TransferMarketRepository,
	transfer_id: String,
	proposed_wage: int,
	duration_seasons: int,
	squad_role: int,
	release_clause: int,
	signing_bonus: int,
	current_season: int,
	current_week: int
) -> Dictionary:
	if repo == null or not repo.offers_by_id.has(transfer_id):
		return {"ok": false, "accepted": false, "error": "Transfer offer not found."}
	var offer: TransferOfferData = repo.offers_by_id[transfer_id] as TransferOfferData
	if offer.status != TransferOfferData.OfferStatus.ACCEPTED:
		return {"ok": false, "accepted": false, "error": "Club fee must be ACCEPTED before player contract talks."}
	if proposed_wage <= 0 or duration_seasons < 1 or duration_seasons > 5 or release_clause < 0 or signing_bonus < 0:
		return {"ok": false, "accepted": false, "error": "Invalid contract terms."}

	var listing: TransferPlayerListing = repo.get_player(offer.player_id)
	if listing == null or listing.player_data == null:
		return {"ok": false, "accepted": false, "error": "Player not found."}

	var buyer_club: Dictionary = repo.get_club(offer.buying_club_id)
	var seller_club: Dictionary = repo.get_club(offer.selling_club_id)
	var buyer_rep: int = int(buyer_club.get("reputation", 40))
	var seller_rep: int = int(seller_club.get("reputation", 40))
	var player_rep: int = listing.player_data.reputation

	var fair_wage: int = TransferPlayerListing.compute_fair_weekly_wage(listing.player_data, squad_role)
	var cur_contract: ContractData = repo.get_active_contract(listing.player_id)
	var cur_wage: int = cur_contract.weekly_wage if cur_contract != null else fair_wage

	# Ambition & club reputation delta: stepping down in reputation demands a wage premium; stepping up makes signing easier
	var rep_gap: float = float(buyer_rep - maxi(seller_rep, player_rep))
	var rep_mult: float = clampf(1.0 - rep_gap * 0.005, 0.86, 1.28)

	# Squad role satisfaction for ambitious/high-OVR players
	var role_mult: float = 1.0
	if listing.get_overall() >= 68 and squad_role >= TransferPlayerListing.SquadRole.BACKUP:
		role_mult = 1.28
	elif squad_role <= TransferPlayerListing.SquadRole.IMPORTANT_PLAYER:
		role_mult = 0.94

	# Duration comfort
	var dur_mult: float = 1.05 if (duration_seasons >= 4 and listing.get_age() <= 21) else 1.0

	var desired_wage: float = maxf(float(fair_wage), float(cur_wage) * 1.04) * rep_mult * role_mult * dur_mult
	var bonus_equiv: float = float(signing_bonus) / float(maxi(1, duration_seasons * ContractData.WEEKS_PER_SEASON))
	var effective_wage: float = float(proposed_wage) + bonus_equiv
	var min_wage: int = int(ceil((desired_wage * 0.92) / 10.0)) * 10

	var accepted: bool = (effective_wage >= float(min_wage))
	var note: String = (
		"%s agreed personal terms: $%d/wk for %d season(s) (%s)." % [
			listing.get_name(), proposed_wage, duration_seasons, TransferPlayerListing.get_role_label(squad_role)
		]
		if accepted else
		"%s rejected personal terms (expects >= $%d/wk or stronger squad role)." % [listing.get_name(), min_wage]
	)

	offer.proposed_contract = {
		"weekly_wage": proposed_wage,
		"duration_seasons": duration_seasons,
		"squad_role": squad_role,
		"release_clause": release_clause,
		"signing_bonus": signing_bonus,
		"player_accepted": accepted,
		"min_acceptable_wage": min_wage
	}
	offer.last_response_reason = note
	offer.add_history_entry("PLAYER", "CONTRACT_ACCEPTED" if accepted else "CONTRACT_REJECTED", proposed_wage, note, current_season, current_week)
	repo.mark_dirty()

	return {
		"ok": true,
		"accepted": accepted,
		"reason": note,
		"min_acceptable_wage": min_wage,
		"offer": offer
	}


## Stage 3: Atomic, Idempotent Transfer Completion.
## Deducts transfer fee + signing bonus ONCE, credits selling club ONCE, updates contracts & squad registration.
static func complete_transfer(
	repo: TransferMarketRepository,
	transfer_id: String,
	current_season: int,
	current_week: int,
	is_match_active: bool = false
) -> Dictionary:
	if is_match_active:
		return {"ok": false, "error": "Cannot complete transfers during an active match."}
	if repo == null or not repo.offers_by_id.has(transfer_id):
		return {"ok": false, "error": "Transfer offer '%s' not found." % transfer_id}

	var offer: TransferOfferData = repo.offers_by_id[transfer_id] as TransferOfferData

	# Strict idempotency guard: repeated completion requests NEVER charge twice or duplicate registration!
	var tx_id: String = offer.completion_tx_id if not offer.completion_tx_id.is_empty() else "tx_complete_%s" % offer.transfer_id
	if offer.status == TransferOfferData.OfferStatus.COMPLETED or repo.has_processed_tx(tx_id):
		return {
			"ok": false,
			"already_processed": true,
			"transaction_id": tx_id,
			"error": "Transfer '%s' was already completed (tx: %s)." % [transfer_id, tx_id]
		}

	if offer.status != TransferOfferData.OfferStatus.ACCEPTED:
		return {"ok": false, "error": "Transfer offer must be ACCEPTED before completion."}
	if offer.proposed_contract.is_empty() or not bool(offer.proposed_contract.get("player_accepted", false)):
		return {"ok": false, "error": "Player must accept personal contract terms before completing transfer."}

	var listing: TransferPlayerListing = repo.get_player(offer.player_id)
	if listing == null:
		return {"ok": false, "error": "Target player no longer exists."}
	if listing.club_id != offer.selling_club_id:
		return {"ok": false, "error": "Player ownership changed; transfer can no longer be completed."}

	var buyer: Dictionary = repo.get_club(offer.buying_club_id)
	var seller: Dictionary = repo.get_club(offer.selling_club_id)
	if buyer.is_empty() or seller.is_empty():
		return {"ok": false, "error": "Buying or selling club record missing."}

	var fee: int = offer.negotiated_fee
	var proposed_wage: int = int(offer.proposed_contract.get("weekly_wage", 150))
	var duration_seasons: int = int(offer.proposed_contract.get("duration_seasons", 2))
	var squad_role: int = int(offer.proposed_contract.get("squad_role", TransferPlayerListing.SquadRole.ROTATION))
	var release_clause: int = int(offer.proposed_contract.get("release_clause", 0))
	var signing_bonus: int = int(offer.proposed_contract.get("signing_bonus", 0))

	# Pre-validate all contract terms BEFORE any financial or squad mutation (strict atomicity guarantee)
	if fee <= 0 or proposed_wage <= 0 or duration_seasons < 1 or duration_seasons > 5 or release_clause < 0 or signing_bonus < 0:
		return {"ok": false, "error": "Invalid transfer or personal contract terms; transaction aborted atomically."}

	# Re-verify selling-club operational minimum squad BEFORE recording tx_id or mutating any state
	var seller_guard: Dictionary = SquadManagementSystem.validate_selling_club_after_departure(repo, offer.selling_club_id, offer.player_id)
	if not bool(seller_guard.get("ok", false)):
		return seller_guard

	var total_upfront: int = fee + signing_bonus

	# Financial & wage budget verification (non-negative strict guarantee)
	var buyer_budget: int = int(buyer.get("transfer_budget", 0))
	if total_upfront > buyer_budget:
		return {"ok": false, "error": "Insufficient transfer budget ($%d required vs $%d available)." % [total_upfront, buyer_budget]}

	var buyer_wage_bill: int = repo.compute_club_weekly_wage_bill(offer.buying_club_id)
	var buyer_wage_budget: int = int(buyer.get("wage_budget", 0))
	if buyer_wage_bill + proposed_wage > buyer_wage_budget:
		return {
			"ok": false,
			"error": "Exceeds club wage budget ($%d/wk projected vs $%d/wk limit)." % [buyer_wage_bill + proposed_wage, buyer_wage_budget]
		}

	# Record transaction ID BEFORE mutating state to ensure strict idempotency
	offer.completion_tx_id = tx_id
	repo.record_processed_tx(tx_id, {
		"type": "PERMANENT_TRANSFER",
		"transfer_id": offer.transfer_id,
		"player_id": offer.player_id,
		"buying_club_id": offer.buying_club_id,
		"selling_club_id": offer.selling_club_id,
		"fee": fee,
		"signing_bonus": signing_bonus,
		"date": "S%d W%d" % [current_season, current_week]
	})

	# 1. Update buying & selling club finances atomically
	buyer["transfer_budget"] = maxi(0, buyer_budget - total_upfront)
	seller["transfer_budget"] = int(seller.get("transfer_budget", 0)) + fee

	# 2. Transfer authoritative player registration (single-club ownership guaranteed)
	listing.club_id = offer.buying_club_id
	listing.transfer_listed = false
	listing.availability = TransferPlayerListing.Availability.AVAILABLE
	listing.squad_role = squad_role
	listing.shirt_number = _allocate_free_shirt_number(repo, offer.buying_club_id, listing.shirt_number)
	if listing.player_data != null:
		listing.player_data.current_club_id = offer.buying_club_id
		if not listing.is_career_pro:
			listing.player_data.squad_status = TransferPlayerListing.get_role_label(squad_role)

	# 3. Terminate selling club contract & sign new buying club contract
	var c_res: Dictionary = ContractManagementSystem.create_contract(
		repo, offer.player_id, offer.buying_club_id, proposed_wage,
		duration_seasons, squad_role, release_clause, signing_bonus,
		current_season, current_week, true
	)
	if not bool(c_res.get("ok", false)):
		return c_res

	# 4. Mark offer COMPLETED & withdraw any competing open offers for the same player
	offer.status = TransferOfferData.OfferStatus.COMPLETED
	offer.last_response_reason = "Permanent transfer completed for $%d (tx: %s)." % [fee, tx_id]
	offer.add_history_entry("SYSTEM", "COMPLETED", fee, offer.last_response_reason, current_season, current_week)

	for oid in repo.offers_by_id.keys():
		var other: TransferOfferData = repo.offers_by_id[oid] as TransferOfferData
		if other != null and other != offer and other.player_id == offer.player_id and other.is_open():
			other.status = TransferOfferData.OfferStatus.WITHDRAWN
			other.last_response_reason = "Player completed transfer to %s." % str(buyer.get("name", offer.buying_club_id))

	# 5. Append transfer history
	var record: Dictionary = {
		"transaction_id": tx_id,
		"transfer_id": offer.transfer_id,
		"player_id": offer.player_id,
		"player_name": listing.get_name(),
		"position": listing.get_position(),
		"overall": listing.get_overall(),
		"buying_club_id": offer.buying_club_id,
		"buying_club_name": str(buyer.get("name", offer.buying_club_id)),
		"selling_club_id": offer.selling_club_id,
		"selling_club_name": str(seller.get("name", offer.selling_club_id)),
		"fee": fee,
		"signing_bonus": signing_bonus,
		"weekly_wage": proposed_wage,
		"date": "S%d W%d" % [current_season, current_week]
	}
	repo.transfer_history.push_front(record)
	repo.mark_dirty()

	return {
		"ok": true,
		"transaction_id": tx_id,
		"offer": offer,
		"player": listing,
		"contract": c_res.get("contract", null),
		"record": record
	}


static func _allocate_free_shirt_number(repo: TransferMarketRepository, club_id: String, preferred: int) -> int:
	var used: Dictionary = {}
	for p in repo.get_club_players(club_id):
		used[p.shirt_number] = true
	var num: int = clampi(preferred, 1, 99)
	while used.has(num) and num < 99:
		num += 1
	while used.has(num) and num > 1:
		num -= 1
	return num
