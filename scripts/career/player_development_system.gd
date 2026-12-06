class_name PlayerDevelopmentSystem
extends RefCounted

## Phase 10 Bounded Player Development & Performance Progression System.
## Connects match performance and training to XP, bounded position-specific
## attribute growth (capped by potential & MAX_ATTR), stamina/fatigue lifecycle,
## and form/morale dynamics without arbitrary inflation.
## Pure, deterministic, autoload-free.

const BASE_MATCH_ENERGY_COST: int = 24
const BASE_MATCH_FATIGUE_GAIN: int = 16
const MAX_MATCH_ATTR_GAINS: int = 2


## Computes bounded XP, wage/bonus money, match energy/fatigue cost, form/morale deltas,
## and earned position-specific match attribute gains (strictly bounded by player.potential).
static func evaluate_match_development(
	player: PlayerData,
	stats: MatchStats,
	weekly_wage: int
) -> Dictionary:
	if player == null or stats == null:
		return {
			"xp_earned": 0,
			"money_earned": 0,
			"energy_cost": 0,
			"fatigue_gain": 0,
			"form_delta": 0,
			"morale_delta": 0,
			"attribute_gains": {}
		}

	var mins: int = clampi(stats.minutes_played, 0, 90)
	var min_ratio: float = clampf(float(mins) / 90.0, 0.20, 1.0)

	# 1. Transparent XP calculation
	var base_xp: int = int(round(35.0 * min_ratio))
	var rating_bonus_xp: int = int(round(maxf(0.0, stats.match_rating - 5.5) * 18.0))
	var action_xp: int = (
		stats.goals * 20
		+ stats.assists * 14
		+ stats.tackles * 5
		+ stats.interceptions * 6
		+ stats.successful_passes * 2
		+ stats.saves * 10
		+ (12 if stats.clean_sheet and mins >= 45 else 0)
	)
	var result_xp: int = 25 if stats.get_result_code() == "WIN" else (10 if stats.get_result_code() == "DRAW" else 5)
	var discipline_xp_penalty: int = 15 if (stats.red_cards > 0 or stats.was_dismissed) else 0
	var xp_earned: int = clampi(base_xp + rating_bonus_xp + action_xp + result_xp - discipline_xp_penalty, 15, 320)

	# 2. Match wage + performance bonus
	var win_bonus: int = 90 if stats.get_result_code() == "WIN" else (35 if stats.get_result_code() == "DRAW" else 15)
	var motm_bonus: int = 50 if stats.is_man_of_the_match else 0
	var clean_sheet_bonus: int = 25 if (stats.clean_sheet and player.position in ["GK", "CB", "LB", "RB", "CDM"] and mins >= 45) else 0
	var money_earned: int = maxi(25, int(round(float(weekly_wage) * 0.6))) + win_bonus + stats.goals * 25 + stats.assists * 15 + motm_bonus + clean_sheet_bonus

	# 3. Stamina & fatigue lifecycle scaled by actual minutes played & player stamina
	var stamina_mitigation: float = clampf(1.0 - (float(player.stamina - 50) / 180.0), 0.72, 1.10)
	var energy_cost: int = clampi(int(round(float(BASE_MATCH_ENERGY_COST) * min_ratio * stamina_mitigation)), 6, 30)
	var fatigue_gain: int = clampi(int(round(float(BASE_MATCH_FATIGUE_GAIN) * min_ratio * stamina_mitigation)), 4, 24)

	# 4. Form & Morale deltas
	var form_delta: int = int(round((stats.match_rating - 6.3) * 4.5))
	if stats.was_dismissed:
		form_delta -= 6
	form_delta = clampi(form_delta, -14, 14)

	var morale_delta: int = 6 if stats.get_result_code() == "WIN" else (1 if stats.get_result_code() == "DRAW" else -5)
	if stats.is_man_of_the_match:
		morale_delta += 6
	if stats.was_dismissed:
		morale_delta -= 8
	elif stats.match_rating >= 7.8:
		morale_delta += 3
	elif stats.match_rating <= 5.2:
		morale_delta -= 3
	morale_delta = clampi(morale_delta, -15, 15)

	# 5. Bounded position-specific match attribute development (max 2 +1 gains per match)
	var attr_gains: Dictionary = _compute_match_attribute_gains(player, stats, mins)

	return {
		"xp_earned": xp_earned,
		"money_earned": money_earned,
		"energy_cost": energy_cost,
		"fatigue_gain": fatigue_gain,
		"form_delta": form_delta,
		"morale_delta": morale_delta,
		"attribute_gains": attr_gains
	}


static func _compute_match_attribute_gains(player: PlayerData, stats: MatchStats, mins: int) -> Dictionary:
	var gains: Dictionary = {}
	if mins < 20 or stats.was_dismissed or stats.match_rating < 6.4:
		return gains

	# Candidate performance triggers prioritized by actual actions performed + position role
	var candidates: Array[String] = []
	var bucket: String = MatchRatingSystem.get_role_bucket(player.position)

	if stats.goals >= 1 or stats.shots_on_target >= 2:
		candidates.append("shooting")
		candidates.append("composure")
	if stats.assists >= 1 or (stats.successful_passes >= 5 and stats.get_pass_accuracy() >= 70.0):
		candidates.append("passing")
		candidates.append("vision")
	if stats.tackles >= 2:
		candidates.append("tackling")
	if stats.interceptions >= 1:
		candidates.append("interceptions")
		candidates.append("positioning")
	if stats.saves >= 1 and bucket == "GK":
		candidates.append("reflexes")
		candidates.append("handling")
	if stats.clean_sheet and mins >= 45 and bucket in ["DEF", "GK"]:
		candidates.append("positioning")
		if bucket == "DEF":
			candidates.append("marking")

	# Position fallback for strong all-round match rating (>= 7.5)
	if stats.match_rating >= 7.5:
		match bucket:
			"FWD":
				candidates.append("positioning")
				candidates.append("dribbling")
			"MID":
				candidates.append("decisions")
				candidates.append("first_touch")
			"DEF":
				candidates.append("marking")
				candidates.append("strength")
			"GK":
				candidates.append("reflexes")
				candidates.append("handling")

	# Allow 1 gain for solid match (6.4..7.7), up to 2 gains for standout match (>= 7.8)
	var budget: int = 2 if stats.match_rating >= 7.8 else 1
	var cap: int = clampi(player.potential, 50, PlayerData.MAX_ATTR)

	for attr_key in candidates:
		if gains.size() >= mini(budget, MAX_MATCH_ATTR_GAINS):
			break
		if gains.has(attr_key):
			continue
		if not PlayerData.ATTRIBUTE_LABELS.has(attr_key):
			continue
		var cur: int = player.get_attribute(attr_key)
		if cur < cap and cur < PlayerData.MAX_ATTR:
			gains[attr_key] = 1

	return gains


## Applies attribute gains bounded by player's development potential (respects MAX_ATTR).
static func apply_bounded_attribute_gains(player: PlayerData, gains: Dictionary) -> Dictionary:
	var applied: Dictionary = {}
	if player == null:
		return applied
	var cap: int = clampi(player.potential, 50, PlayerData.MAX_ATTR)
	for attr_key in gains.keys():
		var key_str: String = String(attr_key)
		var delta: int = int(gains[attr_key])
		if delta <= 0:
			applied[key_str] = player.modify_attribute(key_str, delta)
			continue
		var cur: int = player.get_attribute(key_str)
		var headroom: int = maxi(0, cap - cur)
		var effective: int = mini(delta, headroom)
		applied[key_str] = player.modify_attribute(key_str, effective) if effective > 0 else 0
	return applied
