class_name PlayerData
extends Resource

## Core serializable resource holding a footballer's identity, attributes,
## progression, energy/fatigue state, and career statistics.

const MIN_ATTR: int = 1
const MAX_ATTR: int = 100

const POSITIONS: Array[String] = [
	"ST", "LW", "RW", "CAM", "CM", "CDM", "CB", "LB", "RB", "GK"
]

const PREFERRED_FEET: Array[String] = ["Right", "Left", "Both"]

const ATTRIBUTE_GROUPS: Dictionary = {
	"Physical": ["pace", "stamina", "strength", "agility"],
	"Technical": ["shooting", "passing", "dribbling", "first_touch"],
	"Mental": ["vision", "composure", "decisions", "positioning"],
	"Defensive": ["tackling", "marking", "interceptions"],
	"Goalkeeping": ["reflexes", "handling"]
}

const ATTRIBUTE_LABELS: Dictionary = {
	"pace": "Pace",
	"stamina": "Stamina",
	"strength": "Strength",
	"agility": "Agility",
	"shooting": "Shooting",
	"passing": "Passing",
	"dribbling": "Dribbling",
	"first_touch": "First Touch",
	"vision": "Vision",
	"composure": "Composure",
	"decisions": "Decisions",
	"positioning": "Positioning",
	"tackling": "Tackling",
	"marking": "Marking",
	"interceptions": "Interceptions",
	"reflexes": "Reflexes",
	"handling": "Handling"
}

const POSITION_WEIGHTS: Dictionary = {
	"ST": {
		"shooting": 0.24, "positioning": 0.16, "pace": 0.14, "dribbling": 0.12,
		"first_touch": 0.10, "composure": 0.10, "strength": 0.08, "agility": 0.06
	},
	"LW": {
		"pace": 0.20, "dribbling": 0.20, "agility": 0.14, "shooting": 0.14,
		"passing": 0.12, "first_touch": 0.10, "positioning": 0.05, "stamina": 0.05
	},
	"RW": {
		"pace": 0.20, "dribbling": 0.20, "agility": 0.14, "shooting": 0.14,
		"passing": 0.12, "first_touch": 0.10, "positioning": 0.05, "stamina": 0.05
	},
	"CAM": {
		"passing": 0.20, "vision": 0.18, "dribbling": 0.16, "first_touch": 0.12,
		"shooting": 0.12, "decisions": 0.10, "agility": 0.06, "composure": 0.06
	},
	"CM": {
		"passing": 0.20, "stamina": 0.14, "vision": 0.14, "decisions": 0.12,
		"dribbling": 0.10, "first_touch": 0.10, "tackling": 0.10, "positioning": 0.10
	},
	"CDM": {
		"tackling": 0.18, "interceptions": 0.18, "marking": 0.14, "positioning": 0.14,
		"passing": 0.12, "stamina": 0.10, "strength": 0.08, "decisions": 0.06
	},
	"CB": {
		"marking": 0.22, "tackling": 0.22, "interceptions": 0.16, "strength": 0.14,
		"positioning": 0.12, "composure": 0.08, "pace": 0.06
	},
	"LB": {
		"pace": 0.18, "stamina": 0.16, "tackling": 0.16, "marking": 0.14,
		"interceptions": 0.12, "passing": 0.12, "positioning": 0.06, "agility": 0.06
	},
	"RB": {
		"pace": 0.18, "stamina": 0.16, "tackling": 0.16, "marking": 0.14,
		"interceptions": 0.12, "passing": 0.12, "positioning": 0.06, "agility": 0.06
	},
	"GK": {
		"reflexes": 0.36, "handling": 0.34, "positioning": 0.12, "composure": 0.08,
		"agility": 0.06, "decisions": 0.04
	}
}

# Identity
@export var player_name: String = "Bima Pratama"
@export var age: int = 16
@export var nationality: String = "Indonesia"
@export var position: String = "ST"
@export var preferred_foot: String = "Right"

# Progression & Career State
@export var level: int = 1
@export var xp: int = 0
@export var xp_to_next_level: int = 100
@export var money: int = 250
@export var energy: int = 100
@export var max_energy: int = 100
@export var fatigue: int = 0
@export var current_club_id: String = "garuda_youth_fc"
@export var season: int = 1
@export var week: int = 1
@export var potential: int = 84
@export var form: int = 60
@export var morale: int = 65
@export var squad_status: String = "Youth Prospect"
@export var manager_confidence: int = 55
@export var reputation: int = 15

# Physical Attributes
@export var pace: int = 55
@export var stamina: int = 55
@export var strength: int = 50
@export var agility: int = 55

# Technical Attributes
@export var shooting: int = 55
@export var passing: int = 52
@export var dribbling: int = 55
@export var first_touch: int = 54

# Mental Attributes
@export var vision: int = 50
@export var composure: int = 50
@export var decisions: int = 50
@export var positioning: int = 52

# Defensive Attributes
@export var tackling: int = 42
@export var marking: int = 40
@export var interceptions: int = 42

# Goalkeeping Attributes
@export var reflexes: int = 28
@export var handling: int = 28

# Career Statistics
@export var matches_played: int = 0
@export var starts: int = 0
@export var sub_appearances: int = 0
@export var minutes_played: int = 0
@export var wins: int = 0
@export var draws: int = 0
@export var losses: int = 0
@export var goals: int = 0
@export var assists: int = 0
@export var passes_attempted: int = 0
@export var passes_completed: int = 0
@export var shots: int = 0
@export var shots_on_target: int = 0
@export var tackles: int = 0
@export var career_interceptions: int = 0
@export var saves: int = 0
@export var clean_sheets: int = 0
@export var fouls_committed: int = 0
@export var yellow_cards: int = 0
@export var red_cards: int = 0
@export var total_rating_sum: float = 0.0
@export var best_match_rating: float = 0.0
@export var man_of_the_match_awards: int = 0

# Persistent idempotency log, career milestones & active season club objective
var applied_match_ids: Array[String] = []
var unlocked_milestones: Array[String] = []
var club_objective: Dictionary = {}

# Career News Log (most recent first)
var news_feed: Array[Dictionary] = []


static func create_new(
	p_name: String,
	p_age: int,
	p_nationality: String,
	p_position: String,
	p_foot: String
) -> PlayerData:
	var data := PlayerData.new()
	data.player_name = p_name.strip_edges()
	if data.player_name.is_empty():
		data.player_name = "Bima Pratama"
	data.age = clampi(p_age, 15, 35)
	data.nationality = p_nationality.strip_edges()
	if data.nationality.is_empty():
		data.nationality = "Indonesia"
	data.position = p_position if POSITIONS.has(p_position) else "ST"
	data.preferred_foot = p_foot if PREFERRED_FEET.has(p_foot) else "Right"
	data.apply_position_template(data.position)
	return data


func apply_position_template(pos: String) -> void:
	position = pos if POSITIONS.has(pos) else "ST"
	# Reset baseline 16-year-old youth prospect attributes
	pace = 54
	stamina = 55
	strength = 48
	agility = 54
	shooting = 48
	passing = 52
	dribbling = 52
	first_touch = 52
	vision = 50
	composure = 49
	decisions = 50
	positioning = 51
	tackling = 44
	marking = 42
	interceptions = 43
	reflexes = 25
	handling = 25

	match position:
		"ST":
			shooting = 64
			positioning = 62
			pace = 61
			composure = 58
			dribbling = 57
			first_touch = 58
			strength = 55
			tackling = 34
			marking = 32
		"LW", "RW":
			pace = 66
			dribbling = 64
			agility = 63
			first_touch = 59
			shooting = 57
			passing = 56
			stamina = 58
			tackling = 36
		"CAM":
			passing = 64
			vision = 63
			dribbling = 62
			first_touch = 60
			decisions = 58
			shooting = 57
			agility = 58
			tackling = 40
		"CM":
			passing = 62
			stamina = 62
			vision = 59
			decisions = 58
			first_touch = 58
			dribbling = 57
			tackling = 55
			positioning = 57
		"CDM":
			tackling = 62
			interceptions = 62
			marking = 59
			positioning = 60
			stamina = 61
			strength = 58
			passing = 57
			shooting = 44
		"CB":
			marking = 64
			tackling = 64
			interceptions = 61
			strength = 62
			positioning = 60
			composure = 56
			pace = 52
			shooting = 36
			dribbling = 44
		"LB", "RB":
			pace = 63
			stamina = 62
			tackling = 59
			marking = 57
			interceptions = 56
			passing = 56
			agility = 58
			shooting = 43
		"GK":
			reflexes = 65
			handling = 64
			positioning = 58
			composure = 56
			agility = 57
			decisions = 55
			pace = 42
			shooting = 28
			dribbling = 35
			tackling = 35

	_clamp_all_attributes()


func _clamp_all_attributes() -> void:
	for group_keys in ATTRIBUTE_GROUPS.values():
		for key in group_keys:
			set_attribute(key, get_attribute(key))


func get_attribute(key: String) -> int:
	if ATTRIBUTE_LABELS.has(key):
		return int(get(key))
	return MIN_ATTR


func set_attribute(key: String, value: int) -> void:
	if ATTRIBUTE_LABELS.has(key):
		set(key, clampi(value, MIN_ATTR, MAX_ATTR))


func modify_attribute(key: String, delta: int) -> int:
	if not ATTRIBUTE_LABELS.has(key):
		return 0
	var before: int = get_attribute(key)
	var after: int = clampi(before + delta, MIN_ATTR, MAX_ATTR)
	set(key, after)
	return after - before


func calculate_overall() -> int:
	var weights: Dictionary = POSITION_WEIGHTS.get(position, POSITION_WEIGHTS["ST"])
	var weighted_sum: float = 0.0
	var total_weight: float = 0.0
	for attr_key in weights.keys():
		var w: float = float(weights[attr_key])
		weighted_sum += float(get_attribute(String(attr_key))) * w
		total_weight += w
	if total_weight <= 0.0:
		return 50
	return clampi(int(round(weighted_sum / total_weight)), 1, 99)


func add_xp(amount: int) -> Array[int]:
	var levels_gained: Array[int] = []
	if amount <= 0:
		return levels_gained
	xp += amount
	while xp >= xp_to_next_level:
		xp -= xp_to_next_level
		level += 1
		xp_to_next_level = int(round(100.0 * pow(1.22, float(level - 1))))
		levels_gained.append(level)
		# Level-up reward: slight composure & stamina boost and energy refresh
		modify_attribute("composure", 1)
		modify_attribute("decisions", 1)
		energy = mini(max_energy, energy + 15)
	return levels_gained


func get_average_rating() -> float:
	if matches_played <= 0:
		return 0.0
	return total_rating_sum / float(matches_played)


func get_pass_accuracy() -> float:
	if passes_attempted <= 0:
		return 0.0
	return (float(passes_completed) / float(passes_attempted)) * 100.0


func has_applied_match(match_id: String) -> bool:
	if match_id.is_empty():
		return false
	return applied_match_ids.has(match_id)


func record_applied_match(match_id: String) -> void:
	if match_id.is_empty() or applied_match_ids.has(match_id):
		return
	applied_match_ids.append(match_id)
	if applied_match_ids.size() > 64:
		applied_match_ids.pop_front()


func add_news(headline: String, body: String, category: String = "Career") -> void:
	var entry: Dictionary = {
		"season": season,
		"week": week,
		"category": category,
		"headline": headline,
		"body": body
	}
	news_feed.push_front(entry)
	if news_feed.size() > 25:
		news_feed.resize(25)


func to_dict() -> Dictionary:
	var attrs: Dictionary = {}
	for group_keys in ATTRIBUTE_GROUPS.values():
		for key in group_keys:
			attrs[key] = get_attribute(key)

	return {
		"identity": {
			"player_name": player_name,
			"age": age,
			"nationality": nationality,
			"position": position,
			"preferred_foot": preferred_foot
		},
		"progression": {
			"level": level,
			"xp": xp,
			"xp_to_next_level": xp_to_next_level,
			"money": money,
			"energy": energy,
			"max_energy": max_energy,
			"fatigue": fatigue,
			"current_club_id": current_club_id,
			"season": season,
			"week": week,
			"overall": calculate_overall(),
			"potential": potential,
			"form": form,
			"morale": morale,
			"squad_status": squad_status,
			"manager_confidence": manager_confidence,
			"reputation": reputation
		},
		"attributes": attrs,
		"stats": {
			"matches_played": matches_played,
			"starts": starts,
			"sub_appearances": sub_appearances,
			"minutes_played": minutes_played,
			"wins": wins,
			"draws": draws,
			"losses": losses,
			"goals": goals,
			"assists": assists,
			"passes_attempted": passes_attempted,
			"passes_completed": passes_completed,
			"shots": shots,
			"shots_on_target": shots_on_target,
			"tackles": tackles,
			"interceptions": career_interceptions,
			"saves": saves,
			"clean_sheets": clean_sheets,
			"fouls_committed": fouls_committed,
			"yellow_cards": yellow_cards,
			"red_cards": red_cards,
			"total_rating_sum": total_rating_sum,
			"best_match_rating": best_match_rating,
			"man_of_the_match_awards": man_of_the_match_awards
		},
		"career_meta": {
			"applied_match_ids": applied_match_ids.duplicate(),
			"unlocked_milestones": unlocked_milestones.duplicate(),
			"club_objective": club_objective.duplicate(true)
		},
		"news_feed": news_feed.duplicate(true)
	}


static func from_dict(data: Dictionary) -> PlayerData:
	var identity: Dictionary = data.get("identity", {}) if data.get("identity") is Dictionary else {}
	var prog: Dictionary = data.get("progression", {}) if data.get("progression") is Dictionary else {}
	var attrs: Dictionary = data.get("attributes", {}) if data.get("attributes") is Dictionary else {}
	var stats: Dictionary = data.get("stats", {}) if data.get("stats") is Dictionary else {}

	var p := create_new(
		str(identity.get("player_name", "Bima Pratama")),
		int(identity.get("age", 16)),
		str(identity.get("nationality", "Indonesia")),
		str(identity.get("position", "ST")),
		str(identity.get("preferred_foot", "Right"))
	)

	p.level = maxi(1, int(prog.get("level", 1)))
	p.xp = maxi(0, int(prog.get("xp", 0)))
	p.xp_to_next_level = maxi(50, int(prog.get("xp_to_next_level", 100)))
	p.money = maxi(0, int(prog.get("money", 250)))
	p.max_energy = clampi(int(prog.get("max_energy", 100)), 50, 200)
	p.energy = clampi(int(prog.get("energy", 100)), 0, p.max_energy)
	p.fatigue = clampi(int(prog.get("fatigue", 0)), 0, 100)
	p.current_club_id = str(prog.get("current_club_id", "garuda_youth_fc"))
	p.season = maxi(1, int(prog.get("season", 1)))
	p.week = maxi(1, int(prog.get("week", 1)))
	p.potential = clampi(int(prog.get("potential", 84)), 65, 99)
	p.form = clampi(int(prog.get("form", 60)), 0, 100)
	p.morale = clampi(int(prog.get("morale", 65)), 0, 100)
	p.squad_status = str(prog.get("squad_status", "Youth Prospect"))
	p.manager_confidence = clampi(int(prog.get("manager_confidence", 55)), 0, 100)
	p.reputation = clampi(int(prog.get("reputation", 15)), 0, 100)

	for group_keys in ATTRIBUTE_GROUPS.values():
		for key in group_keys:
			if attrs.has(key):
				p.set_attribute(key, int(attrs[key]))

	p.matches_played = maxi(0, int(stats.get("matches_played", 0)))
	p.starts = maxi(0, int(stats.get("starts", p.matches_played)))
	p.sub_appearances = maxi(0, int(stats.get("sub_appearances", 0)))
	p.minutes_played = maxi(0, int(stats.get("minutes_played", p.matches_played * 90)))
	p.wins = maxi(0, int(stats.get("wins", 0)))
	p.draws = maxi(0, int(stats.get("draws", 0)))
	p.losses = maxi(0, int(stats.get("losses", 0)))
	p.goals = maxi(0, int(stats.get("goals", 0)))
	p.assists = maxi(0, int(stats.get("assists", 0)))
	p.passes_attempted = maxi(0, int(stats.get("passes_attempted", 0)))
	p.passes_completed = maxi(0, int(stats.get("passes_completed", 0)))
	p.shots = maxi(0, int(stats.get("shots", 0)))
	p.shots_on_target = maxi(0, int(stats.get("shots_on_target", 0)))
	p.tackles = maxi(0, int(stats.get("tackles", 0)))
	p.career_interceptions = maxi(0, int(stats.get("interceptions", 0)))
	p.saves = maxi(0, int(stats.get("saves", 0)))
	p.clean_sheets = maxi(0, int(stats.get("clean_sheets", 0)))
	p.fouls_committed = maxi(0, int(stats.get("fouls_committed", 0)))
	p.yellow_cards = maxi(0, int(stats.get("yellow_cards", 0)))
	p.red_cards = maxi(0, int(stats.get("red_cards", 0)))
	p.total_rating_sum = maxf(0.0, float(stats.get("total_rating_sum", 0.0)))
	p.best_match_rating = clampf(float(stats.get("best_match_rating", 0.0)), 0.0, 10.0)
	p.man_of_the_match_awards = maxi(0, int(stats.get("man_of_the_match_awards", 0)))

	p.applied_match_ids.clear()
	p.unlocked_milestones.clear()
	p.club_objective.clear()
	var meta: Variant = data.get("career_meta", {})
	if meta is Dictionary:
		var m_dict: Dictionary = meta as Dictionary
		var raw_ids: Variant = m_dict.get("applied_match_ids", [])
		if raw_ids is Array:
			for mid in raw_ids:
				p.record_applied_match(str(mid))
		var raw_ms: Variant = m_dict.get("unlocked_milestones", [])
		if raw_ms is Array:
			for ms in raw_ms:
				var ms_str: String = str(ms)
				if not ms_str.is_empty() and not p.unlocked_milestones.has(ms_str):
					p.unlocked_milestones.append(ms_str)
		var raw_obj: Variant = m_dict.get("club_objective", {})
		if raw_obj is Dictionary:
			p.club_objective = (raw_obj as Dictionary).duplicate(true)

	p.news_feed.clear()
	var raw_news: Variant = data.get("news_feed", [])
	if raw_news is Array:
		for item in raw_news:
			if item is Dictionary:
				p.news_feed.append({
					"season": int(item.get("season", p.season)),
					"week": int(item.get("week", p.week)),
					"category": str(item.get("category", "Career")),
					"headline": str(item.get("headline", "Career Update")),
					"body": str(item.get("body", ""))
				})

	return p
