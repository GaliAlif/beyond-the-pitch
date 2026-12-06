class_name TeamRoster
extends RefCounted

## Data-driven 11v11 team roster holding 11 active starters, configurable substitutes,
## formation assignment, attacking direction, and unique match player identities.

class RosterEntry extends RefCounted:
	var player_id: String = ""
	var team_id: int = 0
	var shirt_number: int = 1
	var display_name: String = ""
	var position: String = "CM"
	var role: String = "CM"
	var formation_slot: int = -1
	var is_starter: bool = false
	var is_substitute: bool = false
	var is_goalkeeper: bool = false
	var is_career_pro: bool = false
	var player_data: PlayerData = null


const STARTER_COUNT: int = 11
const DEFAULT_BENCH_SIZE: int = 5

const HOME_SQUAD_NAMES: Array[String] = [
	"Hendra Gunawan", "Rama Wijaya", "Bayu Santoso", "Bagas Pratama",
	"Dedi Setiawan", "Ilham Saputra", "Fajar Nugroho", "Rizky Mahendra",
	"Naufal Hidayat", "Andi Kurniawan", "Satria Ramadhan",
	"Yoga Permana", "Teguh Wibowo", "Reza Maulana", "Galih Prakoso", "Eko Prasetyo"
]

const AWAY_SQUAD_NAMES: Array[String] = [
	"Darmawan", "Hadi Kusuma", "Surya Putra", "Irwan Hakim",
	"Wahyu Lestari", "Budi Hartono", "Taufik Akbar", "Agus Salim",
	"Arif Rahman", "Hendra Jaya", "Dimas Aditya",
	"Rendi Firmansyah", "Feri Irawan", "Yusuf Anwar", "Candra Dewi", "Iqbal Farhan"
]

const BENCH_POSITIONS: Array[String] = ["GK", "CB", "CM", "LW", "ST"]

var team_id: int = 0
var club_id: String = ""
var club_name: String = ""
var short_name: String = ""
var formation_id: String = "4-3-3"
var attack_direction: int = 1 # +1 attacks right, -1 attacks left
var primary_color: Color = Color(0.84, 0.16, 0.16)
var secondary_color: Color = Color(0.97, 0.98, 0.99)

var starters: Array[RosterEntry] = []
var substitutes: Array[RosterEntry] = []


static func build_for_club(
	p_team_id: int,
	club: Dictionary,
	p_formation_id: String,
	p_attack_direction: int,
	career_pro: PlayerData = null,
	bench_size: int = DEFAULT_BENCH_SIZE
) -> TeamRoster:
	var roster := TeamRoster.new()
	roster.team_id = p_team_id
	roster.club_id = str(club.get("id", "club_%d" % p_team_id))
	roster.club_name = str(club.get("name", "Home FC" if p_team_id == 0 else "Away FC"))
	roster.short_name = str(club.get("short_name", "HOM" if p_team_id == 0 else "AWY"))
	roster.attack_direction = 1 if p_attack_direction >= 0 else -1
	roster.primary_color = Color.from_string(str(club.get("primary_color", "#D62828")), Color(0.84, 0.16, 0.16))
	roster.secondary_color = Color.from_string(str(club.get("secondary_color", "#F8F9FA")), Color.WHITE)

	var formation: FormationData = FormationData.get_formation(p_formation_id)
	if formation == null:
		push_error("TeamRoster: Failed to load formation '%s'." % p_formation_id)
		return roster
	roster.formation_id = formation.id

	var club_rating: int = clampi(int(club.get("rating", 60)), 45, 88)
	var name_pool: Array[String] = HOME_SQUAD_NAMES if p_team_id == 0 else AWAY_SQUAD_NAMES
	var team_prefix: String = "home" if p_team_id == 0 else "away"

	var pro_slot: int = -1
	if career_pro != null:
		pro_slot = formation.find_best_slot_for_position(career_pro.position)

	# Build 11 active starters with guaranteed unique shirt numbers
	var used_shirts: Dictionary = {}
	for i in range(formation.slots.size()):
		var slot: Dictionary = formation.slots[i]
		var entry := RosterEntry.new()
		entry.team_id = p_team_id
		entry.formation_slot = i
		entry.is_starter = true
		entry.is_substitute = false
		entry.is_goalkeeper = bool(slot.get("is_goalkeeper", false))
		entry.role = str(slot.get("role", "CM"))
		var preferred_num: int = _default_shirt_number(i, entry.role, entry.is_goalkeeper)
		while used_shirts.has(preferred_num):
			preferred_num += 1
		used_shirts[preferred_num] = true
		entry.shirt_number = preferred_num

		if i == pro_slot and career_pro != null:
			entry.player_id = "%s_pro_%02d" % [team_prefix, i + 1]
			entry.display_name = career_pro.player_name
			entry.position = career_pro.position
			entry.is_career_pro = true
			# Reference existing CareerManager PlayerData directly — never duplicate career state
			entry.player_data = career_pro
		else:
			var slot_pos: String = str(slot.get("position", "CM"))
			var p_name: String = name_pool[i % name_pool.size()]
			entry.player_id = "%s_%02d_%s" % [team_prefix, i + 1, str(slot.get("slot_id", "P")).to_lower()]
			entry.display_name = p_name
			entry.position = slot_pos
			entry.is_career_pro = false
			entry.player_data = _create_scaled_squad_player(p_name, slot_pos, club_rating, i)

		roster.starters.append(entry)

	# Build configurable bench substitutes (not spawned onto pitch)
	var clamped_bench: int = clampi(bench_size, 0, 7)
	for b in range(clamped_bench):
		var sub := RosterEntry.new()
		var sub_pos: String = BENCH_POSITIONS[b % BENCH_POSITIONS.size()]
		var sub_name: String = name_pool[(STARTER_COUNT + b) % name_pool.size()]
		sub.player_id = "%s_sub_%02d" % [team_prefix, b + 1]
		sub.team_id = p_team_id
		sub.shirt_number = 12 + b
		sub.display_name = sub_name
		sub.position = sub_pos
		sub.role = "SUB"
		sub.formation_slot = -1
		sub.is_starter = false
		sub.is_substitute = true
		sub.is_goalkeeper = (sub_pos == "GK")
		sub.is_career_pro = false
		sub.player_data = _create_scaled_squad_player(sub_name, sub_pos, maxi(45, club_rating - 2), STARTER_COUNT + b)
		roster.substitutes.append(sub)

	return roster


static func _default_shirt_number(slot_index: int, role: String, is_gk: bool) -> int:
	if is_gk:
		return 1
	match role:
		"RB":
			return 2
		"LB":
			return 3
		"LCB":
			return 4
		"RCB":
			return 5
		"CDM", "LCDM":
			return 6
		"RW", "RM", "RAM":
			return 7
		"LCM", "RCM", "RCDM":
			return 8 if slot_index % 2 == 0 else 6
		"ST", "RST":
			return 9
		"CAM", "LST":
			return 10
		"LW", "LM", "LAM":
			return 11
		_:
			return slot_index + 1


static func _create_scaled_squad_player(p_name: String, pos: String, target_rating: int, seed_idx: int) -> PlayerData:
	var p: PlayerData = PlayerData.create_new(p_name, 18 + (seed_idx % 8), "Indonesia", pos, "Right")
	var base_ovr: int = p.calculate_overall()
	var delta: int = target_rating - base_ovr
	# Small deterministic variance per squad slot so teammates aren't identical clones
	var jitter: int = (seed_idx % 3) - 1
	for group_keys in PlayerData.ATTRIBUTE_GROUPS.values():
		for key in group_keys:
			p.modify_attribute(String(key), delta + jitter)
	return p


func get_career_pro_entry() -> RosterEntry:
	for entry in starters:
		if entry.is_career_pro:
			return entry
	return null


func get_goalkeeper_entry() -> RosterEntry:
	for entry in starters:
		if entry.is_goalkeeper:
			return entry
	return null


func get_entry_by_id(pid: String) -> RosterEntry:
	for entry in starters:
		if entry.player_id == pid:
			return entry
	for sub in substitutes:
		if sub.player_id == pid:
			return sub
	return null


func substitute_player(out_player_id: String, in_player_id: String) -> Dictionary:
	var out_idx: int = -1
	for i in range(starters.size()):
		if starters[i].player_id == out_player_id:
			out_idx = i
			break
	if out_idx == -1:
		return {"ok": false, "error": "Outgoing player '%s' is not an active starter." % out_player_id}

	var in_idx: int = -1
	for j in range(substitutes.size()):
		if substitutes[j].player_id == in_player_id:
			in_idx = j
			break
	if in_idx == -1:
		return {"ok": false, "error": "Incoming player '%s' is not on the bench." % in_player_id}

	var out_entry: RosterEntry = starters[out_idx]
	var in_entry: RosterEntry = substitutes[in_idx]

	# Preserve GK invariant: only allow GK-for-GK substitution
	if out_entry.is_goalkeeper != in_entry.is_goalkeeper:
		return {"ok": false, "error": "Goalkeepers can only be substituted for another goalkeeper."}

	in_entry.formation_slot = out_entry.formation_slot
	in_entry.role = out_entry.role
	in_entry.is_starter = true
	in_entry.is_substitute = false

	out_entry.formation_slot = -1
	out_entry.is_starter = false
	out_entry.is_substitute = true

	starters[out_idx] = in_entry
	substitutes[in_idx] = out_entry
	return {"ok": true, "out": out_entry, "in": in_entry}


func validate() -> Dictionary:
	if starters.size() != STARTER_COUNT:
		return {"ok": false, "error": "TeamRoster[%s]: Expected %d starters, got %d." % [short_name, STARTER_COUNT, starters.size()]}

	var gk_count: int = 0
	var seen_ids: Dictionary = {}
	var seen_slots: Dictionary = {}

	for entry in starters:
		if entry.player_id.is_empty():
			return {"ok": false, "error": "TeamRoster[%s]: Starter has empty player_id." % short_name}
		if seen_ids.has(entry.player_id):
			return {"ok": false, "error": "TeamRoster[%s]: Duplicate player_id '%s'." % [short_name, entry.player_id]}
		seen_ids[entry.player_id] = true

		if entry.formation_slot < 0 or entry.formation_slot >= STARTER_COUNT:
			return {"ok": false, "error": "TeamRoster[%s]: Starter '%s' has invalid formation_slot %d." % [short_name, entry.player_id, entry.formation_slot]}
		if seen_slots.has(entry.formation_slot):
			return {"ok": false, "error": "TeamRoster[%s]: Duplicate formation_slot %d." % [short_name, entry.formation_slot]}
		seen_slots[entry.formation_slot] = true

		if entry.team_id != team_id:
			return {"ok": false, "error": "TeamRoster[%s]: Starter '%s' team_id mismatch." % [short_name, entry.player_id]}
		if entry.is_substitute or not entry.is_starter:
			return {"ok": false, "error": "TeamRoster[%s]: Starter '%s' has inconsistent starter/substitute flags." % [short_name, entry.player_id]}
		if entry.player_data == null:
			return {"ok": false, "error": "TeamRoster[%s]: Starter '%s' missing PlayerData reference." % [short_name, entry.player_id]}
		if entry.is_goalkeeper:
			gk_count += 1

	if gk_count != 1:
		return {"ok": false, "error": "TeamRoster[%s]: Expected exactly 1 active goalkeeper, found %d." % [short_name, gk_count]}

	for sub in substitutes:
		if sub.player_id.is_empty() or seen_ids.has(sub.player_id):
			return {"ok": false, "error": "TeamRoster[%s]: Substitute has empty or duplicate player_id '%s'." % [short_name, sub.player_id]}
		seen_ids[sub.player_id] = true
		if sub.is_starter or not sub.is_substitute:
			return {"ok": false, "error": "TeamRoster[%s]: Substitute '%s' has invalid active flags." % [short_name, sub.player_id]}

	return {"ok": true, "error": ""}
