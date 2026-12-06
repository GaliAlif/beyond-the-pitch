class_name TransferMarketSystem
extends RefCounted

## Phase 12 Transfer Market System.
## Provides deterministic browsing, search, multi-criteria filtering, sorting,
## O(1)-invalidated filter caching, and detailed player profile snapshots
## backed by TransferMarketRepository and canonical PlayerData.

var _cached_repo_version: int = -1
var _cached_filter_key: String = ""
var _cached_results: Array[TransferPlayerListing] = []
var cache_hits: int = 0
var cache_misses: int = 0


func invalidate_cache() -> void:
	_cached_repo_version = -1
	_cached_filter_key = ""
	_cached_results.clear()


func browse_players(
	repo: TransferMarketRepository,
	filter: TransferMarketFilter = null
) -> Array[TransferPlayerListing]:
	if repo == null or not repo.is_initialized:
		return []

	var f: TransferMarketFilter = filter if filter != null else TransferMarketFilter.new()
	var key: String = f.get_cache_key()
	if repo.version_counter == _cached_repo_version and key == _cached_filter_key:
		cache_hits += 1
		return _cached_results.duplicate()

	cache_misses += 1
	var matched: Array[TransferPlayerListing] = []
	for pid in repo.players_by_id.keys():
		var listing: TransferPlayerListing = repo.players_by_id[pid] as TransferPlayerListing
		if listing != null and f.matches(listing):
			matched.append(listing)

	var sort_key: String = f.sort_by.strip_edges().to_lower()
	var desc: bool = f.sort_desc
	matched.sort_custom(func(a: TransferPlayerListing, b: TransferPlayerListing) -> bool:
		var va: int = 0
		var vb: int = 0
		match sort_key:
			"age":
				va = a.get_age()
				vb = b.get_age()
			"value":
				va = a.market_value
				vb = b.market_value
			"potential":
				va = a.get_potential()
				vb = b.get_potential()
			_: # "rating"
				va = a.get_overall()
				vb = b.get_overall()
		if va != vb:
			return (va > vb) if desc else (va < vb)
		if a.get_overall() != b.get_overall():
			return a.get_overall() > b.get_overall()
		return a.player_id < b.player_id
	)

	_cached_repo_version = repo.version_counter
	_cached_filter_key = key
	_cached_results = matched
	return matched.duplicate()


static func get_player_profile(
	repo: TransferMarketRepository,
	player_id: String,
	current_season: int = 1,
	current_week: int = 1
) -> Dictionary:
	if repo == null:
		return {}
	var listing: TransferPlayerListing = repo.get_player(player_id)
	if listing == null or listing.player_data == null:
		return {}

	var pd: PlayerData = listing.player_data
	var club: Dictionary = repo.get_club(listing.club_id)
	var contract: ContractData = repo.get_active_contract(player_id)

	var attrs: Dictionary = {}
	for g_keys in PlayerData.ATTRIBUTE_GROUPS.values():
		for k in g_keys:
			attrs[String(k)] = pd.get_attribute(String(k))

	return {
		"player_id": listing.player_id,
		"player_name": pd.player_name,
		"age": pd.age,
		"nationality": pd.nationality,
		"position": pd.position,
		"position_group": TransferPlayerListing.get_position_group(pd.position),
		"preferred_foot": pd.preferred_foot,
		"overall": pd.calculate_overall(),
		"potential": pd.potential,
		"reputation": pd.reputation,
		"club_id": listing.club_id,
		"club_name": str(club.get("name", "Free Agent")),
		"club_short_name": str(club.get("short_name", "FA")),
		"club_league": str(club.get("league", "")),
		"market_value": listing.market_value,
		"transfer_listed": listing.transfer_listed,
		"availability": listing.availability,
		"availability_label": TransferPlayerListing.get_availability_label(listing.availability),
		"squad_role": listing.squad_role,
		"squad_role_label": TransferPlayerListing.get_role_label(listing.squad_role),
		"is_youth": listing.is_youth,
		"is_career_pro": listing.is_career_pro,
		"is_available": listing.is_available,
		"shirt_number": listing.shirt_number,
		"contract_id": contract.contract_id if contract != null else "",
		"contract_status": ContractData.get_status_name(contract.status) if contract != null else "NONE",
		"weekly_wage": contract.weekly_wage if contract != null else 0,
		"remaining_weeks": contract.get_remaining_weeks(current_season, current_week) if contract != null else 0,
		"expiration_label": contract.get_expiration_date_label() if contract != null else "N/A",
		"release_clause": contract.release_clause if contract != null else 0,
		"attributes": attrs
	}
