class_name MatchRatingSystem
extends RefCounted

## Phase 10 Transparent Position-Aware Match Rating Calculator.
## Evaluates position/role contribution, goals, assists, shooting efficiency,
## passing volume & accuracy, tackles & interceptions, goalkeeper saves & clean sheets,
## discipline (fouls, yellow/red cards, mistakes), minutes played, and team result.
## Pure, deterministic, autoload-free.

const MIN_RATING: float = 3.5
const MAX_RATING: float = 10.0
const BASE_RATING: float = 6.0


static func get_role_bucket(position: String) -> String:
	match position:
		"GK":
			return "GK"
		"CB", "LB", "RB", "CDM":
			return "DEF"
		"CM", "CAM":
			return "MID"
		_:
			return "FWD"


## Computes a transparent, itemized match rating from MatchStats & player position.
## Prevents disproportionate inflation from irrelevant/low-impact actions and damps
## extreme swings on very short substitute cameos.
static func evaluate(stats: MatchStats, player_position: String) -> Dictionary:
	if stats == null:
		return {
			"final_rating": BASE_RATING,
			"is_man_of_the_match": false,
			"breakdown": {}
		}

	var bucket: String = get_role_bucket(player_position)
	var mins: int = clampi(stats.minutes_played, 0, 90)
	# Cameo dampening: players with < 15 minutes have smaller rating swings toward 6.0
	var minutes_factor: float = 1.0 if mins >= 30 else clampf(0.45 + (float(mins) / 30.0) * 0.55, 0.45, 1.0)

	# 1. Attacking impact (goals, assists, shots on target)
	var goal_w: float = 1.25 if bucket == "FWD" else (1.15 if bucket == "MID" else 1.05)
	var assist_w: float = 0.85 if bucket == "MID" else 0.78
	var attacking: float = minf(3.20, float(stats.goals) * goal_w) + minf(2.00, float(stats.assists) * assist_w)
	var sot_w: float = 0.16 if bucket == "FWD" else (0.12 if bucket == "MID" else 0.06)
	attacking += minf(0.55, float(stats.shots_on_target) * sot_w)
	# Penalize wasteful high-volume off-target shooting slightly (prevents shot-spam inflation)
	var off_target: int = maxi(0, stats.shots - stats.shots_on_target)
	if off_target >= 4 and stats.goals == 0:
		attacking -= minf(0.35, float(off_target - 3) * 0.08)

	# 2. Passing contribution (accuracy + meaningful completion volume)
	var passing: float = 0.0
	var pass_vol_w: float = 0.065 if bucket == "MID" else (0.05 if bucket == "DEF" else 0.045)
	passing += minf(0.60, float(stats.successful_passes) * pass_vol_w)
	if stats.passes >= 3:
		var acc: float = stats.get_pass_accuracy()
		if acc >= 82.0:
			passing += 0.55 if bucket == "MID" else 0.45
		elif acc >= 65.0:
			passing += 0.30 if bucket == "MID" else 0.25
		elif acc < 45.0:
			passing -= 0.35 if bucket == "MID" else 0.25

	# 3. Defensive contribution (tackles, interceptions, clean sheet for defenders)
	var tackle_w: float = 0.30 if bucket == "DEF" else (0.20 if bucket == "MID" else 0.12)
	var intercept_w: float = 0.28 if bucket == "DEF" else (0.22 if bucket == "MID" else 0.12)
	var defending: float = minf(1.25, float(stats.tackles) * tackle_w) + minf(1.10, float(stats.interceptions) * intercept_w)
	if bucket == "DEF" and stats.clean_sheet and mins >= 45:
		defending += 0.65

	# 4. Goalkeeper contribution (saves, clean sheet, goals conceded moderation)
	var goalkeeping: float = 0.0
	if bucket == "GK":
		goalkeeping += minf(2.40, float(stats.saves) * 0.55)
		if stats.clean_sheet and mins >= 45:
			goalkeeping += 0.90
		elif stats.opponent_team_score >= 3:
			goalkeeping -= minf(0.75, float(stats.opponent_team_score - 2) * 0.25)
	else:
		# Outfield emergency goal-line blocks/saves (bounded)
		goalkeeping += minf(0.50, float(stats.saves) * 0.20)

	# 5. Discipline & Mistakes (fouls, yellow cards, red card / dismissal, costly errors)
	var discipline: float = 0.0
	discipline -= minf(0.60, float(stats.fouls_committed) * 0.15)
	discipline -= minf(0.70, float(stats.yellow_cards) * 0.35)
	if stats.red_cards > 0 or stats.was_dismissed:
		discipline -= 1.25
	discipline -= minf(0.90, float(stats.mistakes) * 0.45)

	# 6. Team result contribution
	var team_result: float = 0.0
	match stats.get_result_code():
		"WIN":
			team_result = 0.45
		"DRAW":
			team_result = 0.10
		"LOSS":
			team_result = -0.35

	var raw_delta: float = (attacking + passing + defending + goalkeeping + team_result) * minutes_factor + discipline
	var final_rating: float = snappedf(clampf(BASE_RATING + raw_delta, MIN_RATING, MAX_RATING), 0.1)
	var is_motm: bool = final_rating >= 8.2 and stats.get_result_code() != "LOSS" and not stats.was_dismissed and mins >= 30

	return {
		"final_rating": final_rating,
		"is_man_of_the_match": is_motm,
		"role_bucket": bucket,
		"minutes_factor": minutes_factor,
		"breakdown": {
			"base": BASE_RATING,
			"attacking": snappedf(attacking, 0.01),
			"passing": snappedf(passing, 0.01),
			"defending": snappedf(defending, 0.01),
			"goalkeeping": snappedf(goalkeeping, 0.01),
			"discipline": snappedf(discipline, 0.01),
			"team_result": snappedf(team_result, 0.01)
		}
	}
