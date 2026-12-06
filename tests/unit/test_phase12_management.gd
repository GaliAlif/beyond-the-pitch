extends SceneTree

## Phase 12 Headless Unit Test Suite (Autoload-Free)
## Covers: Transfer Market, Contracts, Multi-Stage Negotiations, Squad Management,
## Club Finances, Active-Match Lock, and Deterministic Serialization / Idempotency.

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % msg)


func _load_clubs() -> Array[Dictionary]:
	var text: String = FileAccess.get_file_as_string("res://data/clubs.json")
	var parsed: Variant = JSON.parse_string(text)
	var out: Array[Dictionary] = []
	if parsed is Dictionary and (parsed as Dictionary).get("clubs", []) is Array:
		for c in (parsed as Dictionary)["clubs"]:
			if c is Dictionary:
				out.append(c as Dictionary)
	return out


func _create_fixture_repo() -> Dictionary:
	var clubs: Array[Dictionary] = _load_clubs()
	var pro: PlayerData = PlayerData.create_new("Bima Pratama", 17, "Indonesia", "ST", "Right")
	pro.current_club_id = "garuda_youth_fc"
	pro.season = 1
	pro.week = 1
	var repo := TransferMarketRepository.new()
	repo.initialize_deterministic(clubs, pro, 1, 1)
	return {"repo": repo, "pro": pro, "clubs": clubs}


func _initialize() -> void:
	print("=== PHASE 12 UNIT TEST SUITE: TRANSFER MARKET, CONTRACTS & SQUAD MANAGEMENT ===")
	_test_transfer_market()
	_test_contract_management()
	_test_transfer_negotiation_and_finances()
	_test_squad_management_and_match_lock()
	_test_serialization_and_interrupted_recovery()

	print("=== PHASE 12 UNIT SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_transfer_market() -> void:
	print("-- [1/5] Transfer Market Tests --")
	var fx1: Dictionary = _create_fixture_repo()
	var fx2: Dictionary = _create_fixture_repo()
	var repo: TransferMarketRepository = fx1["repo"]
	var repo2: TransferMarketRepository = fx2["repo"]
	var pro: PlayerData = fx1["pro"]

	_assert(repo.is_initialized, "Repository initializes cleanly")
	_assert(repo.clubs_by_id.size() == 8, "All 8 clubs from clubs.json loaded")
	_assert(repo.players_by_id.size() == 128, "Deterministic 8 clubs x 16 players = 128 listings")

	# Deterministic stability across restarts
	var sample_pid: String = "persibaya_united_st1"
	var p1: TransferPlayerListing = repo.get_player(sample_pid)
	var p2: TransferPlayerListing = repo2.get_player(sample_pid)
	_assert(p1 != null and p2 != null, "Deterministic player ID exists across fresh initializations")
	_assert(p1.get_name() == p2.get_name(), "Player name is deterministic across fresh initializations")
	_assert(p1.get_overall() == p2.get_overall(), "Player OVR is deterministic across fresh initializations")
	_assert(p1.market_value == p2.market_value, "Player market value is deterministic across fresh initializations")

	# Canonical PlayerData reference for Career Pro
	var pro_listing: TransferPlayerListing = repo.get_player(TransferMarketRepository.CAREER_PRO_ID)
	_assert(pro_listing != null and pro_listing.is_career_pro, "Career Pro registered in authoritative repo")
	_assert(pro_listing.player_data == pro, "Career Pro shares single authoritative PlayerData instance")

	# Browse & Filter Cache
	var market := TransferMarketSystem.new()
	var f_all := TransferMarketFilter.new()
	f_all.exclude_club_id = "garuda_youth_fc"
	var all_external: Array[TransferPlayerListing] = market.browse_players(repo, f_all)
	_assert(all_external.size() == 112, "External market excludes own club (128 - 16 = 112)")
	_assert(market.cache_misses == 1 and market.cache_hits == 0, "First browse populates filter cache")

	var all_external_cached: Array[TransferPlayerListing] = market.browse_players(repo, f_all)
	_assert(all_external_cached.size() == 112 and market.cache_hits == 1, "Repeated identical query hits O(1) cache")

	repo.mark_dirty()
	var _after_dirty: Array[TransferPlayerListing] = market.browse_players(repo, f_all)
	_assert(market.cache_misses == 2, "Repository version bump invalidates filter cache")

	# Search by name
	var f_search := TransferMarketFilter.new()
	f_search.search_name = p1.get_name().split(" ")[0].to_lower()
	var search_res: Array[TransferPlayerListing] = market.browse_players(repo, f_search)
	var found_p1: bool = false
	for item in search_res:
		if item.player_id == sample_pid:
			found_p1 = true
	_assert(found_p1, "Case-insensitive name search locates target player")

	# Filter by exact position and position group
	var f_gk := TransferMarketFilter.new()
	f_gk.position = "GK"
	var gks: Array[TransferPlayerListing] = market.browse_players(repo, f_gk)
	_assert(gks.size() == 16, "Exact position filter GK returns 2 GKs x 8 clubs = 16")
	var all_gk: bool = true
	for g in gks:
		if g.get_position() != "GK":
			all_gk = false
	_assert(all_gk, "Every result of GK filter has position GK")

	var f_def := TransferMarketFilter.new()
	f_def.position = "DEF"
	var defs: Array[TransferPlayerListing] = market.browse_players(repo, f_def)
	_assert(defs.size() >= 32, "Position group DEF returns all defenders (CB/LB/RB)")

	# Filter by age, OVR, value, listed
	var f_combo := TransferMarketFilter.new()
	f_combo.max_age = 20
	f_combo.min_ovr = 50
	f_combo.max_value = 30000
	var combo_res: Array[TransferPlayerListing] = market.browse_players(repo, f_combo)
	_assert(combo_res.size() > 0, "Combined age/OVR/value filter returns valid young targets")
	var combo_valid: bool = true
	for item in combo_res:
		if item.get_age() > 20 or item.get_overall() < 50 or item.market_value > 30000:
			combo_valid = false
	_assert(combo_valid, "Every result matches combined age, OVR, and value constraints")

	var f_listed := TransferMarketFilter.new()
	f_listed.only_listed = true
	var listed_res: Array[TransferPlayerListing] = market.browse_players(repo, f_listed)
	_assert(listed_res.size() >= 16, "Transfer-listed filter returns deterministic listed players")

	# Sorting: rating, value, potential, age
	for sort_key in ["rating", "value", "potential", "age"]:
		var sf := TransferMarketFilter.new()
		sf.sort_by = sort_key
		sf.sort_desc = (sort_key != "age")
		var sorted: Array[TransferPlayerListing] = market.browse_players(repo, sf)
		var monotonic: bool = true
		for i in range(1, sorted.size()):
			var prev: TransferPlayerListing = sorted[i - 1]
			var cur: TransferPlayerListing = sorted[i]
			match sort_key:
				"rating":
					if prev.get_overall() < cur.get_overall(): monotonic = false
				"value":
					if prev.market_value < cur.market_value: monotonic = false
				"potential":
					if prev.get_potential() < cur.get_potential(): monotonic = false
				"age":
					if prev.get_age() > cur.get_age(): monotonic = false
		_assert(monotonic, "Market sort by '%s' is strictly monotonic" % sort_key)

	# Player profile detail snapshot
	var prof: Dictionary = TransferMarketSystem.get_player_profile(repo, sample_pid, 1, 1)
	_assert(str(prof.get("player_id", "")) == sample_pid, "Profile returns exact player ID")
	_assert(int(prof.get("overall", 0)) == p1.get_overall(), "Profile returns canonical OVR")
	_assert(int(prof.get("weekly_wage", 0)) > 0, "Profile exposes active contract weekly wage")
	_assert((prof.get("attributes", {}) as Dictionary).size() >= 16, "Profile exposes full canonical PlayerData attributes")


func _test_contract_management() -> void:
	print("-- [2/5] Contract Management Tests --")
	var fx: Dictionary = _create_fixture_repo()
	var repo: TransferMarketRepository = fx["repo"]

	var club_id: String = "garuda_youth_fc"
	var all_c: Array[ContractData] = ContractManagementSystem.get_club_contracts(repo, club_id, false)
	var exp_c: Array[ContractData] = ContractManagementSystem.get_club_contracts(repo, club_id, true)
	_assert(all_c.size() == 16, "Club starts with 16 active contracts")
	_assert(exp_c.size() == 2, "Club starts with 2 deterministic expiring contracts for immediate renewal gameplay")

	var target_c: ContractData = exp_c[0]
	var target_pid: String = target_c.player_id

	# Duplicate active contract prevention
	var dup_res: Dictionary = ContractManagementSystem.create_contract(
		repo, target_pid, club_id, 200, 2, TransferPlayerListing.SquadRole.ROTATION, 2000, 0, 1, 1, false
	)
	_assert(not bool(dup_res.get("ok", false)), "Duplicate active contract creation is strictly rejected")

	# Validation: negative wage, invalid duration, negative release clause, invalid dates
	var bad_c := ContractData.new()
	bad_c.contract_id = "ctr_bad"
	bad_c.player_id = target_pid
	bad_c.club_id = club_id
	bad_c.weekly_wage = -50
	bad_c.duration_seasons = 2
	bad_c.start_season = 1
	bad_c.start_week = 1
	bad_c.expiration_season = 3
	bad_c.expiration_week = 1
	_assert(not bool(bad_c.validate().get("ok", false)), "Negative weekly wage fails contract validation")

	bad_c.weekly_wage = 200
	bad_c.expiration_season = 1
	bad_c.expiration_week = 1
	_assert(not bool(bad_c.validate().get("ok", false)), "Expiration date <= start date fails contract validation")

	bad_c.expiration_season = 2
	bad_c.duration_seasons = 0
	_assert(not bool(bad_c.validate().get("ok", false)), "Zero season duration fails contract validation")

	bad_c.duration_seasons = 2
	bad_c.release_clause = -100
	_assert(not bool(bad_c.validate().get("ok", false)), "Negative release clause fails contract validation")

	# Renewal evaluation: lowball rejected
	var low_renew: Dictionary = ContractManagementSystem.renew_contract(
		repo, target_pid, club_id, 50, 3, TransferPlayerListing.SquadRole.BACKUP, 90000, 0, 1, 1
	)
	_assert(not bool(low_renew.get("ok", false)) and bool(low_renew.get("rejected_by_player", false)), "Lowball renewal rejected by player")
	var min_wage: int = int(low_renew.get("min_acceptable_wage", 300))

	# Renewal exceeding club wage budget rejected
	var over_budget: Dictionary = ContractManagementSystem.renew_contract(
		repo, target_pid, club_id, 99999, 2, TransferPlayerListing.SquadRole.KEY_PLAYER, 5000, 0, 1, 1
	)
	_assert(not bool(over_budget.get("ok", false)), "Renewal exceeding club wage budget is rejected")

	# Valid renewal accepted
	var old_cid: String = target_c.contract_id
	var budget_before: int = int(repo.get_club(club_id)["transfer_budget"])
	var ok_renew: Dictionary = ContractManagementSystem.renew_contract(
		repo, target_pid, club_id, maxi(min_wage + 30, target_c.weekly_wage + 20), 2,
		TransferPlayerListing.SquadRole.REGULAR_STARTER, 4500, 200, 1, 1
	)
	_assert(bool(ok_renew.get("ok", false)), "Fair renewal proposal accepted by player")
	var new_c: ContractData = ok_renew.get("contract", null) as ContractData
	_assert(new_c != null and new_c.contract_id != old_cid, "Renewal generates new active contract ID")
	_assert(target_c.status == ContractData.ContractStatus.TERMINATED, "Superseded contract marked TERMINATED")
	_assert(repo.get_active_contract(target_pid).contract_id == new_c.contract_id, "Active contract pointer updated to renewed contract")
	_assert(int(repo.get_club(club_id)["transfer_budget"]) == budget_before - 200, "Signing bonus deducted from transfer budget")

	# Release clause update
	var rc_bad: Dictionary = ContractManagementSystem.update_release_clause(repo, new_c.contract_id, -1)
	_assert(not bool(rc_bad.get("ok", false)), "Negative release clause update rejected")
	var rc_ok: Dictionary = ContractManagementSystem.update_release_clause(repo, new_c.contract_id, 6000)
	_assert(bool(rc_ok.get("ok", false)) and new_c.release_clause == 6000, "Valid release clause update applied")

	# Expiration tracking ACTIVE -> EXPIRING -> EXPIRED
	var alerts_now: Array[Dictionary] = ContractManagementSystem.refresh_contract_statuses(repo, 1, 1, club_id)
	_assert(alerts_now.size() == 1, "Renewing 1 of 2 expiring contracts leaves 1 expiring alert")

	# Advance clock to expiration of new_c (2 seasons = S3 W1)
	var alerts_expiring: Array[Dictionary] = ContractManagementSystem.refresh_contract_statuses(repo, 2, 15, club_id)
	_assert(new_c.status == ContractData.ContractStatus.EXPIRING, "Contract transitions ACTIVE -> EXPIRING within 12 weeks")
	_assert(alerts_expiring.size() >= 1, "Expiring alert generated for approaching contract expiry")

	var _alerts_expired: Array[Dictionary] = ContractManagementSystem.refresh_contract_statuses(repo, 3, 2, club_id)
	_assert(new_c.status == ContractData.ContractStatus.EXPIRED, "Contract transitions EXPIRING -> EXPIRED past end date")


func _test_transfer_negotiation_and_finances() -> void:
	print("-- [3/5] Transfer Negotiation & Financial Integrity Tests --")
	var fx: Dictionary = _create_fixture_repo()
	var repo: TransferMarketRepository = fx["repo"]

	var buyer_id: String = "garuda_youth_fc"
	var seller_id: String = "persibaya_united"
	var target_pid: String = "persibaya_united_cb3" # Transfer-listed affordable player
	var target: TransferPlayerListing = repo.get_player(target_pid)
	var asking: int = TransferNegotiationSystem.compute_club_asking_price(repo, target, 1, 1)
	_assert(asking >= 500, "Deterministic club asking price computed cleanly")

	# Guard checks: own player, insufficient budget, negative fee
	var own_res: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, TransferMarketRepository.CAREER_PRO_ID, 5000, 1, 1)
	_assert(not bool(own_res.get("ok", false)), "Offer for own club's player rejected")

	var neg_res: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, target_pid, -500, 1, 1)
	_assert(not bool(neg_res.get("ok", false)), "Negative transfer fee rejected")

	var broke_res: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, target_pid, 9999999, 1, 1)
	_assert(not bool(broke_res.get("ok", false)), "Offer exceeding transfer budget rejected")

	# NOT_FOR_SALE check
	var nfs_pid: String = ""
	for pid in repo.players_by_id.keys():
		var lp: TransferPlayerListing = repo.players_by_id[pid] as TransferPlayerListing
		if lp.availability == TransferPlayerListing.Availability.NOT_FOR_SALE:
			nfs_pid = lp.player_id
			break
	if not nfs_pid.is_empty():
		var nfs_res: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, nfs_pid, 1000, 1, 1)
		_assert(not bool(nfs_res.get("ok", false)), "Offer for NOT_FOR_SALE player rejected")

	# Lowball offer (< 62% asking) -> REJECTED
	var low_fee: int = maxi(500, int(float(asking) * 0.45))
	var low_res: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, target_pid, low_fee, 1, 1)
	_assert(bool(low_res.get("ok", false)) and str(low_res.get("decision", "")) == "REJECTED", "Lowball offer (<62% ask) rejected by selling club")

	# Reasonable offer (~78% asking) -> COUNTER_OFFER -> Accept Counter -> Stage 2 Contract -> Complete Transfer
	var mid_fee: int = maxi(500, int(round((float(asking) * 0.78) / 50.0)) * 50)
	var mid_res: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, target_pid, mid_fee, 1, 1)
	_assert(bool(mid_res.get("ok", false)) and str(mid_res.get("decision", "")) == "COUNTER_OFFER", "Mid-range bid triggers deterministic COUNTER_OFFER")
	var offer: TransferOfferData = mid_res["offer"] as TransferOfferData
	_assert(offer.counter_fee > mid_fee, "Counter fee exceeds opening low bid")

	# Duplicate open offer for same player rejected
	var dup_offer: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, target_pid, asking, 1, 1)
	_assert(not bool(dup_offer.get("ok", false)), "Duplicate active negotiation for same player rejected")

	# Revised offer slightly closer -> still negotiates or accepts; then accept counter
	var accept_res: Dictionary = TransferNegotiationSystem.accept_counter_offer(repo, offer.transfer_id, 1, 1)
	_assert(bool(accept_res.get("ok", false)) and offer.status == TransferOfferData.OfferStatus.ACCEPTED, "Accepting counter-offer transitions deal to ACCEPTED")

	# Trying to complete before player accepts contract fails
	var premature: Dictionary = TransferNegotiationSystem.complete_transfer(repo, offer.transfer_id, 1, 1)
	_assert(not bool(premature.get("ok", false)), "Transfer cannot complete before player accepts personal terms")

	# Stage 2: Player rejects lowball personal terms
	var p_low: Dictionary = TransferNegotiationSystem.evaluate_player_contract_offer(
		repo, offer.transfer_id, 40, 3, TransferPlayerListing.SquadRole.BACKUP, 90000, 0, 1, 1
	)
	_assert(bool(p_low.get("ok", false)) and not bool(p_low.get("accepted", true)), "Player rejects lowball personal wage")
	var p_min_wage: int = int(p_low.get("min_acceptable_wage", 220))

	# Stage 2: Player accepts fair personal terms
	var offered_wage: int = p_min_wage + 20
	var signing_bonus: int = 250
	var p_ok: Dictionary = TransferNegotiationSystem.evaluate_player_contract_offer(
		repo, offer.transfer_id, offered_wage, 2, TransferPlayerListing.SquadRole.REGULAR_STARTER, 6000, signing_bonus, 1, 1
	)
	_assert(bool(p_ok.get("ok", false)) and bool(p_ok.get("accepted", false)), "Player accepts fair personal contract terms")

	# Stage 3: Atomic permanent transfer completion
	var buyer_budget_before: int = int(repo.get_club(buyer_id)["transfer_budget"])
	var seller_budget_before: int = int(repo.get_club(seller_id)["transfer_budget"])
	var buyer_squad_before: int = repo.get_club_players(buyer_id).size()
	var seller_squad_before: int = repo.get_club_players(seller_id).size()
	var old_contract: ContractData = repo.get_active_contract(target_pid)

	var done_res: Dictionary = TransferNegotiationSystem.complete_transfer(repo, offer.transfer_id, 1, 1)
	_assert(bool(done_res.get("ok", false)), "Permanent transfer completes atomically")
	var tx_id: String = str(done_res.get("transaction_id", ""))
	_assert(not tx_id.is_empty() and repo.has_processed_tx(tx_id), "Unique transaction_id recorded for idempotency")

	# Verify finances, squads, contracts, and history
	_assert(int(repo.get_club(buyer_id)["transfer_budget"]) == buyer_budget_before - offer.negotiated_fee - signing_bonus, "Buyer budget deducted by exact fee + signing bonus")
	_assert(int(repo.get_club(seller_id)["transfer_budget"]) == seller_budget_before + offer.negotiated_fee, "Seller budget credited by exact transfer fee")
	_assert(repo.get_club_players(buyer_id).size() == buyer_squad_before + 1, "Buying club squad size incremented by 1")
	_assert(repo.get_club_players(seller_id).size() == seller_squad_before - 1, "Selling club squad size decremented by 1")
	_assert(target.club_id == buyer_id and target.player_data.current_club_id == buyer_id, "Authoritative PlayerData club_id updated to buying club")
	_assert(old_contract.status == ContractData.ContractStatus.TERMINATED, "Old selling-club contract terminated on transfer")
	var new_contract: ContractData = repo.get_active_contract(target_pid)
	_assert(new_contract != null and new_contract.club_id == buyer_id and new_contract.weekly_wage == offered_wage, "New buying-club contract active with agreed terms")
	_assert(repo.transfer_history.size() == 1, "Transfer history records completed deal")

	# Strict Idempotency: calling complete_transfer again MUST NOT double-charge or duplicate!
	var replay_res: Dictionary = TransferNegotiationSystem.complete_transfer(repo, offer.transfer_id, 1, 1)
	_assert(not bool(replay_res.get("ok", false)) and bool(replay_res.get("already_processed", false)), "Duplicate transfer completion strictly blocked by transaction_id")
	_assert(int(repo.get_club(buyer_id)["transfer_budget"]) == buyer_budget_before - offer.negotiated_fee - signing_bonus, "Duplicate completion does not double-deduct buyer budget")
	_assert(repo.transfer_history.size() == 1, "Duplicate completion does not duplicate transfer history")

	# Withdrawal flow test
	var target2_pid: String = "persibaya_united_cm2"
	var target2: TransferPlayerListing = repo.get_player(target2_pid)
	var ask2: int = TransferNegotiationSystem.compute_club_asking_price(repo, target2, 1, 1)
	var w_bid: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, target2_pid, int(float(ask2) * 0.78), 1, 1)
	var w_offer: TransferOfferData = w_bid["offer"] as TransferOfferData
	var w_res: Dictionary = TransferNegotiationSystem.withdraw_offer(repo, w_offer.transfer_id, 1, 1)
	_assert(bool(w_res.get("ok", false)) and w_offer.status == TransferOfferData.OfferStatus.WITHDRAWN, "Offer withdrawal transitions status to WITHDRAWN")


func _test_squad_management_and_match_lock() -> void:
	print("-- [4/5] Squad Management & Active-Match Safety Lock Tests --")
	var fx: Dictionary = _create_fixture_repo()
	var repo: TransferMarketRepository = fx["repo"]
	var club_id: String = "garuda_youth_fc"

	var ov: Dictionary = SquadManagementSystem.get_squad_overview(repo, club_id, 1, 1)
	_assert(int(ov["squad_size"]) == 16, "Squad overview reports 16 players")
	_assert((ov["starters"] as Array).size() == 11, "Starting XI has exactly 11 players")
	_assert((ov["substitutes"] as Array).size() == 5, "Substitutes has remaining 5 players")
	_assert(float(ov["starting_xi_rating"]) > 40.0 and float(ov["average_age"]) >= 16.0, "Squad ratings and average age computed")

	# Verify Career Pro and GK are in Starting XI
	var has_gk: bool = false
	var has_pro: bool = false
	for s in (ov["starters"] as Array):
		var sp: TransferPlayerListing = s as TransferPlayerListing
		if sp.get_position() == "GK": has_gk = true
		if sp.is_career_pro: has_pro = true
	_assert(has_gk and has_pro, "Starting XI includes GK and Career Pro")

	# Assign squad role
	var target_pid: String = "garuda_youth_fc_cm1"
	var role_res: Dictionary = SquadManagementSystem.assign_squad_role(repo, club_id, target_pid, TransferPlayerListing.SquadRole.IMPORTANT_PLAYER)
	_assert(bool(role_res.get("ok", false)) and repo.get_player(target_pid).squad_role == TransferPlayerListing.SquadRole.IMPORTANT_PLAYER, "Squad role assignment updates listing and contract")

	# Youth promotion
	var youth_pid: String = "garuda_youth_fc_lw2"
	_assert(repo.get_player(youth_pid).is_youth, "Youth slot starts flagged as youth")
	var prom_res: Dictionary = SquadManagementSystem.promote_youth_player(repo, club_id, youth_pid)
	_assert(bool(prom_res.get("ok", false)) and not repo.get_player(youth_pid).is_youth, "Youth player promoted to first team")
	var prom_again: Dictionary = SquadManagementSystem.promote_youth_player(repo, club_id, youth_pid)
	_assert(not bool(prom_again.get("ok", false)), "Promoting an already-senior player rejected")

	# Transfer listing toggle
	var list_on: Dictionary = SquadManagementSystem.set_transfer_listed(repo, club_id, target_pid, true)
	_assert(bool(list_on.get("ok", false)) and repo.get_player(target_pid).transfer_listed, "Player added to transfer list")
	var list_off: Dictionary = SquadManagementSystem.set_transfer_listed(repo, club_id, target_pid, false)
	_assert(bool(list_off.get("ok", false)) and not repo.get_player(target_pid).transfer_listed, "Player removed from transfer list")

	# Duplicate registration & two-club ownership prevention
	var existing_other: TransferPlayerListing = repo.get_player("persibaya_united_st1")
	var two_club: Dictionary = SquadManagementSystem.register_new_signing(repo, club_id, existing_other)
	_assert(not bool(two_club.get("ok", false)), "Registering player already owned by another club rejected (no two-club ownership)")

	# Remove & re-register free agent cleanly
	var rm_res: Dictionary = SquadManagementSystem.remove_transferred_player(repo, club_id, youth_pid, "")
	_assert(bool(rm_res.get("ok", false)) and repo.get_club_players(club_id).size() == 15, "Removing player decrements club squad cleanly")
	var reg_res: Dictionary = SquadManagementSystem.register_new_signing(repo, club_id, repo.get_player(youth_pid))
	_assert(bool(reg_res.get("ok", false)) and repo.get_club_players(club_id).size() == 16, "Re-registering free agent restores squad cleanly")

	# Active-Match Safety Lock (strict zero mutation during active match!)
	_assert(not bool(SquadManagementSystem.assign_squad_role(repo, club_id, target_pid, 0, true).get("ok", false)), "Active-match lock blocks role assignment")
	_assert(not bool(SquadManagementSystem.set_transfer_listed(repo, club_id, target_pid, true, true).get("ok", false)), "Active-match lock blocks transfer listing")
	_assert(not bool(SquadManagementSystem.remove_transferred_player(repo, club_id, target_pid, "", true).get("ok", false)), "Active-match lock blocks player removal")
	_assert(not bool(TransferNegotiationSystem.submit_offer(repo, club_id, "persibaya_united_cb3", 3000, 1, 1, true).get("ok", false)), "Active-match lock blocks transfer offer submission")


func _test_serialization_and_interrupted_recovery() -> void:
	print("-- [5/5] Serialization, Interrupted Negotiation & Idempotency Persistence Tests --")
	var fx: Dictionary = _create_fixture_repo()
	var repo: TransferMarketRepository = fx["repo"]
	var pro: PlayerData = fx["pro"]

	var buyer_id: String = "garuda_youth_fc"
	var p1_id: String = "persibaya_united_cb3"
	var p2_id: String = "persibaya_united_cm2"

	# 1. Complete one full transfer
	var ask1: int = TransferNegotiationSystem.compute_club_asking_price(repo, repo.get_player(p1_id), 1, 1)
	var b1: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, p1_id, ask1, 1, 1)
	var o1: TransferOfferData = b1["offer"] as TransferOfferData
	var _t1: Dictionary = TransferNegotiationSystem.evaluate_player_contract_offer(repo, o1.transfer_id, 500, 2, 2, 7000, 100, 1, 1)
	var c1: Dictionary = TransferNegotiationSystem.complete_transfer(repo, o1.transfer_id, 1, 1)
	_assert(bool(c1.get("ok", false)), "First transfer completes prior to save")

	# 2. Leave second negotiation mid-COUNTER_OFFER (interrupted transfer!)
	var ask2: int = TransferNegotiationSystem.compute_club_asking_price(repo, repo.get_player(p2_id), 1, 1)
	var b2: Dictionary = TransferNegotiationSystem.submit_offer(repo, buyer_id, p2_id, int(float(ask2) * 0.78), 1, 1)
	var o2: TransferOfferData = b2["offer"] as TransferOfferData
	_assert(o2.status == TransferOfferData.OfferStatus.COUNTER_OFFER, "Second transfer left mid-COUNTER_OFFER before save")

	# Round-trip through JSON string
	var json_str: String = JSON.stringify(repo.to_dict())
	var parsed: Variant = JSON.parse_string(json_str)
	_assert(parsed is Dictionary, "Repository serializes to valid JSON")

	var pro_restored: PlayerData = PlayerData.from_dict(pro.to_dict())
	var repo_restored: TransferMarketRepository = TransferMarketRepository.from_dict(parsed as Dictionary, pro_restored)
	_assert(repo_restored.is_initialized, "Restored repository initializes cleanly")
	_assert(repo_restored.players_by_id.size() == 128, "All 128 players preserved across JSON round-trip")
	_assert(repo_restored.get_player(p1_id).club_id == buyer_id, "Completed transfer ownership persisted across reload")
	_assert(repo_restored.get_player(TransferMarketRepository.CAREER_PRO_ID).player_data == pro_restored, "Career Pro links to restored canonical PlayerData")
	_assert(repo_restored.transfer_history.size() == 1, "Transfer history preserved across reload")

	# Idempotency persists across reload!
	var replay_after_reload: Dictionary = TransferNegotiationSystem.complete_transfer(repo_restored, o1.transfer_id, 1, 1)
	_assert(not bool(replay_after_reload.get("ok", false)) and bool(replay_after_reload.get("already_processed", false)), "Completed transfer stays idempotent after JSON save/load")

	# Interrupted negotiation resumes and completes cleanly after reload!
	var o2_restored: TransferOfferData = repo_restored.offers_by_id.get(o2.transfer_id, null) as TransferOfferData
	_assert(o2_restored != null and o2_restored.status == TransferOfferData.OfferStatus.COUNTER_OFFER, "Interrupted COUNTER_OFFER restored accurately")
	_assert(o2_restored.negotiation_history.size() == 2, "Negotiation history preserved across reload")
	var acc2: Dictionary = TransferNegotiationSystem.accept_counter_offer(repo_restored, o2_restored.transfer_id, 1, 1)
	var _t2: Dictionary = TransferNegotiationSystem.evaluate_player_contract_offer(repo_restored, o2_restored.transfer_id, 550, 2, 2, 7500, 0, 1, 1)
	var done2: Dictionary = TransferNegotiationSystem.complete_transfer(repo_restored, o2_restored.transfer_id, 1, 1)
	_assert(bool(acc2.get("ok", false)) and bool(done2.get("ok", false)), "Interrupted negotiation resumes and completes cleanly after reload")
	_assert(repo_restored.get_player(p2_id).club_id == buyer_id, "Resumed transfer updates player club ownership")
