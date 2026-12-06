class_name TransferMarketFilter
extends RefCounted

## Filter and sort specification for TransferMarketSystem browsing & cached queries.

var search_name: String = ""
var position: String = "ALL"        # "ALL", "GK", "DEF", "MID", "FWD", or specific code ("ST", "CM", etc.)
var min_age: int = 15
var max_age: int = 45
var min_ovr: int = 1
var max_ovr: int = 99
var min_value: int = 0
var max_value: int = 999999999
var only_available: bool = false
var only_listed: bool = false
var exclude_club_id: String = ""
var club_id_filter: String = ""
var sort_by: String = "rating"      # "rating" | "age" | "value" | "potential"
var sort_desc: bool = true


func reset() -> void:
	search_name = ""
	position = "ALL"
	min_age = 15
	max_age = 45
	min_ovr = 1
	max_ovr = 99
	min_value = 0
	max_value = 999999999
	only_available = false
	only_listed = false
	exclude_club_id = ""
	club_id_filter = ""
	sort_by = "rating"
	sort_desc = true


func get_cache_key() -> String:
	return "%s|%s|%d|%d|%d|%d|%d|%d|%d|%d|%s|%s|%s|%d" % [
		search_name.strip_edges().to_lower(),
		position.to_upper(),
		min_age,
		max_age,
		min_ovr,
		max_ovr,
		min_value,
		max_value,
		1 if only_available else 0,
		1 if only_listed else 0,
		exclude_club_id,
		club_id_filter,
		sort_by.to_lower(),
		1 if sort_desc else 0
	]


func matches(listing: TransferPlayerListing) -> bool:
	if listing == null or listing.player_data == null:
		return false

	if not exclude_club_id.is_empty() and listing.club_id == exclude_club_id:
		return false
	if not club_id_filter.is_empty() and listing.club_id != club_id_filter:
		return false

	var query: String = search_name.strip_edges().to_lower()
	if not query.is_empty():
		if listing.get_name().to_lower().find(query) == -1:
			return false

	var pos_f: String = position.strip_edges().to_upper()
	if not pos_f.is_empty() and pos_f != "ALL":
		var p_pos: String = listing.get_position().to_upper()
		if pos_f in ["GK", "DEF", "MID", "FWD"]:
			if TransferPlayerListing.get_position_group(p_pos) != pos_f:
				return false
		elif p_pos != pos_f:
			return false

	var age: int = listing.get_age()
	if age < min_age or age > max_age:
		return false

	var ovr: int = listing.get_overall()
	if ovr < min_ovr or ovr > max_ovr:
		return false

	if listing.market_value < min_value or listing.market_value > max_value:
		return false

	if only_listed and not listing.transfer_listed:
		return false

	if only_available:
		if (
			listing.availability == TransferPlayerListing.Availability.NOT_FOR_SALE
			or listing.availability == TransferPlayerListing.Availability.UNAVAILABLE
			or not listing.is_available
		):
			return false

	return true
